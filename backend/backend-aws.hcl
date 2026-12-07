# BACKEND CONFIGURATION TEMPLATE FOR AWS S3
# Used for components that target native AWS (e.g. cluster-eks).
# Credentials come from the ambient AWS credential chain (SSO / env vars).

key    = "%%KEY%%"
bucket = "%%S3_BUCKET%%"
region = "%%S3_REGION%%"

workspace_key_prefix = "state/%%COMPONENT%%"
