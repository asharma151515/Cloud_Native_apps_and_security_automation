# CP2422 Blog Webapp

The [instructions for this project](https://gitlab.bcyber.online/cp2422/assignment-3/-/wikis/Blog-Webapp) are now part of the [main assignment wiki](https://gitlab.bcyber.online/cp2422/assignment-3/-/wikis/home)

## File list

A brief description of files in this project are below, which if you're looking to make comments, or even edits, may be useful:

- **Non-editable** _(unless you're very brave and knowledgable)_
  - **Scripts**
    - `prekustomize.sh`: Prepares the Kubernetes manifests by substituting some variables before deployment. There's **not** anything to change here.
    - `security_checks.sh`: A script prepared by the project creator to do some integration tests. If you fix certain issues, the results of this script may change, but you cannot edit the script itself. It is run in a CI job called `dynamic_test`.
  - **Informational**
    - `README.md`: This file. You're reading it _right now_
    - `LICENSE`: A reminder that everything in here is proprietary and not to be shared without express permission
- **Editable** _(potentially, to a small degree... read the file comments)_
  - **CI files**
    - `.gitlab-ci.yml`: The CI file that defines jobs to deploy the application to Kubernetes, scan for security issues and run various tests. You can only really change the `variables:` section near the top of the file.
  - **Kubernetes manifests**
    - `kutomization.yaml`: This file is used to list all the other files that will be combined and deployed. `kustomize` is a feature built into the `kubectl` command-line tool for Kubernetes. Some of the files are commented out as they may not work without changes _(hint)_.
    - `certificate.yaml`: Defines a TLS/SSL certificate for your blog, but it isn't used by default.
    - `pki.yaml`: Defines the certificate authority that will be used to issue your blog's certificate. We can't use a public one, so we provide our own in this assignment.
    - `mysql-deployment.yaml`: Defines a pod that will run your SQL (database) server, needed by your blog. MySQL is a widely used database system.
    - `wordpress-deployment.yaml`: Defines a pod that will run your blog. It contains PHP (web-scriping language) + Apache (web server) + Wordpress (code).
    - `traefik-ingress.yaml`: Instructs the cluster on settings related to getting web traffic to your deployment.
    - `waf.yaml`: An _unused_ Web Application Firewall that can provide some protections against certain kinds of attack. It would need to be setup correctly to ensure it sits between the world and Wordpress.
