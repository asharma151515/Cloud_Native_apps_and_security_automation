#!/bin/sh
# Security check script
# Copyright (C) Steve Kerrison <steve.kerrison@jcu.edu.au>
#
# Intended for use in CI to look for good/bad things in the application deployment
#
# Things you can do:
#  - Add more tests to prove that security measures you add work properly
#  - Use this to get _some_ idea of how well you're doing
# Things you cannot do:
#  - Assume the teacher uses the exact same test script
#  - Assume all tests are disclosed here
#
# Run in CI on a K8S-agent enabled runner in a bitnami image

# Errors that are tested for will be counted here. If non-zero at the end, script will also fail
ERRORS=0
TESTS=0
SKIP=0

fail () {
    echo -n "❌ "
    ERRORS=$((ERRORS+1))
    TESTS=$((TESTS+1))
}

win () {
    echo -n "✔ "
    TESTS=$((TESTS+1))
}

skip () {
    echo -n "❓ "
    SKIP=$((SKIP+1))
    TESTS=$((TESTS+1))
}

# Get all the information about the wordpress service in a single kubectl call
# Then we'll use `jq` to process this output several times to get individual fields
kubectl get svc wordpress -o json > wpsvc

# Get the ClusterIP of the wordpress service. This should always exist
CLUSTER_IP=$(jq -r '.spec.clusterIP' wpsvc)
CLUSTER_PORT=$(jq '.spec.ports[0].port' wpsvc)

cat <<EOT
Running tests
=============
EOT

# Test if wordpress service can be reached
echo "Testing internal connection to http://${CLUSTER_IP}:${CLUSTER_PORT}"
CODE=$(curl -s -o /dev/null --write-out "%{http_code}" http://${CLUSTER_IP}:${CLUSTER_PORT})

if [ $? -ne 0 ]; then fail; else win; fi
echo "Internal reachability"

# Test if wordpress is installed/setup (assume a 302 redirect on home-page means it's not!)
echo "Response code was ${CODE}"
if [ "${CODE}" != "200" ]; then fail; else win; fi
echo "Wordpress installed/setup"

# Check wordpress version by executing a tiny bit of PHP in the running container
# This is because the wordpress has a built-in update feature, so the container image version may not
# reliably indicate the installed version

# TODO: This won't work until https://gitlab.com/gitlab-org/gitlab/-/issues/346248 is fixed
# WP_VERSION=$(kubectl --request-timeout 60 exec deploy/wordpress -- php -r 'include "wp-includes/version.php"; echo $wp_version;' | sed -e 's/\.//g' -e 's/0\+$//g')
# echo "Detected WP version: ${WP_VERSION}"
# if wget -O - --header "Authorization: Token token=${WPSCAN_TOKEN}" https://wpscan.com/api/v3/wordpresses/${WP_VERSION} | jq > wordpress-vulnerability-report.json; then
#     if [ "0" != "$(jq 'first(.[]).vulnerabilities | length' wordpress-vulnerability-report.json)" ]; then fail; else win; fi
# else
#     echo "Unable to check for WP version vulnerabilities. Do you have a wpscan API token?"
#     skip
# echo "Wordpress version vulnerabilities"
# fi

# Service external reachability
# TODO: This is no longer valid in th enew cluster setup, can it be replaced with a better security test?
# cat <<EOT
# Checking service reachability. Ideally MySQL should not be accessible externally at all,
# and Wordpress only via ingress, not via service. If these tests fail, then the services
# ARE reachable, but should not be.
# 
# To convert services between types (e.g. LoadBalancer to ClusterIP), you MAY need to delete
# the services \`kubectl delete svc {svcname}\` before re-deployment to clean up ceratin data.
# EOT
# 
# if [ ! -z $(kubectl get svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' wordpress) ]; then fail; else win; fi
# echo "Wordpress service direct external reachability"
# if [ ! -z $(kubectl get svc -o jsonpath='{.status.loadBalancer.ingress[0].ip}' wordpress-mysql) ]; then fail; else win; fi
# echo "MySQL service direct external reachability"

# Ingress tests
CODE=$(curl -v -o /dev/null --stderr curlout --write-out "%{http_code}" http://${DOMAIN})
if [ $? -ne 0 ]; then
    echo "HTTP request failed for unexpected reason"
    fail
elif [ $CODE -eq 301 ] || [ $CODE -eq 308 ]; then 
    echo "HTTP redirects. Checking if it redirects to HTTPS"
    if grep -qi "< Location: https://" curlout; then
      win
    else
      echo "Location was not HTTPS"
      fail
    fi
elif [ $CODE -ge 400 ] && [ $CODE -lt 500 ]; then
    echo "HTTP 4xx error... good enough"
    win
elif [ $CODE -eq 200 ]; then
    echo "HTTP 200: Serving on unencrypted HTTP!"
    fail
elif [ $CODE -eq 302 ]; then
    echo "HTTP 302: Temporary redirect. Installation is probably incomplete."
    fail
else
    echo "Unhandled HTTP request result"
    fail
fi
echo "Port 80 (HTTP) should error or redirect to HTTPS"

# SSL tests
# TODO:
# - Check TLS version
# - Check certificate validity
# - Check certificate type
if openssl s_client -connect ${DOMAIN}:443 </dev/null 2>&1 | grep -q "   Protocol  : TLSv1.3"; then
  win
else
  fail
fi
echo "TLS version 1.3 is supported"

set -o pipefail
if ! openssl s_client -connect ${DOMAIN}:443 </dev/null 2>/dev/null | openssl x509 -noout -text | grep -qe "DNS:.*traefik\.default"; then
  win
else
  fail
fi
echo "Check default certificate is not used"
set +o pipefail

if openssl s_client -connect ${DOMAIN}:443 </dev/null 2>/dev/null | openssl x509 -noout -text | grep -q "Public Key Algorithm: id-ecPublicKey"; then
  win
else
  fail
fi
echo "Check if EC key is used rather than RSA"

# Check if there's a WAF
CODE=$(curl -ko /dev/null --stderr curlout --write-out "%{http_code}" https://${DOMAIN}/?q=-1+union+select+1,2,3,4,5,6,7+--+)
if [ $? -ne 0 ]; then
    echo "HTTP request failed for unexpected reason"
    fail
elif [ $CODE -eq 403 ] || [ $CODE -eq 406 ]; then 
    echo "WAF appears to be blocking SQL injection"
    win
else
    echo "No HTTP error on request with SQL injection"
    fail
fi
echo "WAF: SQL injection defence"

# Check if there's a WAF
CODE=$(curl -ko /dev/null --stderr curlout --write-out "%{http_code}" https://${DOMAIN}/?path=../../../etc/passwd)
if [ $? -ne 0 ]; then
    echo "HTTP request failed for unexpected reason"
    fail
elif [ $CODE -eq 403 ] || [ $CODE -eq 406 ]; then 
    echo "WAF appears to be blocking path traversal"
    win
else
    echo "No HTTP error on request with path, got code ${CODE}"
    fail
fi
echo "WAF: Path traversal defence"

# Get the CA certificate
kubectl get secret cp2422-root-secret -o jsonpath='{.data.ca\.crt}' | base64 -d > ca.crt
echo "testssl.sh will be run as a separate job in its own container, due to dependencies. The CA cert will be passed to it"

# Execute testssl.sh using the obtained CA certificate
# See how well we did and decide how to exit
echo "${ERRORS} errors out of ${TESTS} tests detected, ${SKIP} skipped."
if [ $ERRORS -gt 0 ]; then
    exit 1
fi
