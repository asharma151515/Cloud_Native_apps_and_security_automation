#!/bin/sh
# Prekustomize
#
# A script to substitute some environment variables, because kustomize won't do it.
# Also, envsubst can't do in-place substitution, so deal with that

envsubst '$CI_REGISTRY,$CI_PROJECT_NAMESPACE,$MYSQL_VERSION,$CI_DEPENDENCY_PROXY_GROUP_IMAGE_PREFIX' < mysql-deployment.yaml > tmp && mv tmp mysql-deployment.yaml
envsubst '$CI_REGISTRY,$CI_PROJECT_NAMESPACE,$WORDPRESS_VERSION,$DOMAIN,$CI_DEPENDENCY_PROXY_GROUP_IMAGE_PREFIX' < wordpress-deployment.yaml > tmp && mv tmp wordpress-deployment.yaml
envsubst '$DOMAIN' < certificate.yaml > tmp && mv tmp certificate.yaml
