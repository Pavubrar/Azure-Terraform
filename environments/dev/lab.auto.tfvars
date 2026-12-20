# Public configuration only. Turning a flag off after deployment plans deletion.
enable_database      = true
enable_app_service   = false
enable_data_storage  = true
enable_vm            = false
enable_container_job = true
# Entra identity metadata, never a password.
sql_admin_name      = "admin@MngEnvMCAP517100.onmicrosoft.com"
sql_admin_object_id = "d10c1b64-74e2-4205-b3af-6d24d28ca6c8"
# Enable only with verified images. Disable App Service when moving the API.
enable_container_api = true

# Canada Central restricts new SQL servers on this subscription.
workload_region = "canadaeast"
# Keep the manual migration job on its verified default image.
image_digest = "sha256:42a19ccb02bd3d204071aa9f4ea9ed60ffaf7222ce6640a6a4c5832176f63d8b"

# First API baseline from pipeline 15, build 216.
api_digest = "sha256:154ba91ea41e14fc35bf7138265074799f5975ccd7ad1ddcb7f95e157961835b"
