#!/usr/bin/env bash
# Run once as the subscription administrator. Never run inside the lab pipeline.
set -euo pipefail
sub=f1c89731-86b0-4cd4-bd2d-f2347c1d62d2
state=sttfdevf1c8973186b0
rg=rg-terraform-state
lab=rg-migration-dev
[[ $(az account show --query id -o tsv) == "$sub" ]] || { echo "Select $sub first"; exit 1; }
me=$(az ad signed-in-user show --query id -o tsv)
for group in "$rg" "$lab"; do
  if [[ $(az group exists -n "$group") == false ]]; then
    az group create -n "$group" -l canadacentral -o none
  fi
done
if ! az storage account show -g "$rg" -n "$state" -o none 2>/dev/null; then
  az storage account create -g "$rg" -n "$state" -l canadacentral --sku Standard_LRS --kind StorageV2 \
    --https-only true --min-tls-version TLS1_2 --allow-blob-public-access false --allow-shared-key-access false -o none
fi
id=$(az storage account show -g "$rg" -n "$state" --query id -o tsv)
az storage account blob-service-properties update -g "$rg" -n "$state" --enable-versioning true \
  --enable-delete-retention true --delete-retention-days 30 \
  --enable-container-delete-retention true --container-delete-retention-days 30 -o none
az storage container-rm create -g "$rg" --storage-account "$state" -n tfstate --public-access off -o none
scope="$id/blobServices/default/containers/tfstate"
az role assignment create --role 'Storage Blob Data Contributor' --scope "$scope" \
  --assignee-object-id "$me" --assignee-principal-type User -o none
az lock create -g "$rg" -n protect-tfstate --lock-type CanNotDelete -o none
# Optional second run with the verified enterprise application object ID.
if [[ -n ${1:-} ]]; then
  az ad sp show --id "$1" --query id -o tsv | grep -ixq "$1"
  az role assignment create --assignee-object-id "$1" --assignee-principal-type ServicePrincipal \
    --role 'Storage Blob Data Contributor' --scope "$scope" -o none
  az role assignment create --assignee-object-id "$1" --assignee-principal-type ServicePrincipal \
    --role Contributor --scope "/subscriptions/$sub/resourceGroups/$lab" -o none
fi
