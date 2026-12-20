# Public configuration only. Turning a flag off after deployment plans deletion.
enable_database      = true
enable_app_service   = false
enable_data_storage  = true
enable_vm            = false
enable_container_job = false
# Entra identity metadata, never a password.
sql_admin_name      = "admin@MngEnvMCAP517100.onmicrosoft.com"
sql_admin_object_id = "d10c1b64-74e2-4205-b3af-6d24d28ca6c8"
# Enable only with verified images. Disable App Service when moving the API.
enable_container_api = false
