#!/usr/bin/env bash
# Azure/GitHub 연결 최초 1회 설정. 저장소 폴더 안에서 실행: bash setup-azure.sh
set -euo pipefail

RG=RG_STUDY
APP=study-app
CONTAINER=study-stage
IDENTITY=id-github-study-app

SUB_ID=$(az account show --query id -o tsv)
TENANT_ID=$(az account show --query tenantId -o tsv)
LOCATION=$(az group show -n "$RG" --query location -o tsv)
# ACR 이름은 전 세계에서 유일해야 하므로 구독 ID로 접미사를 만듦
ACR=${ACR:-studyacr$(printf %s "$SUB_ID" | md5sum | cut -c1-8)}

REPO=$(gh repo view --json nameWithOwner -q .nameWithOwner)
IFS=$'\t' read -r OWNER OWNER_ID NAME REPO_ID CREATED < <(
  gh api "repos/$REPO" --jq '[.owner.login, .owner.id, .name, .id, .created_at] | @tsv')

echo "구독: $SUB_ID / 저장소: $OWNER/$NAME / ACR: $ACR"
read -r -p "이 설정으로 진행할까요? (y/N) " OK
[[ $OK == [yY] ]] || exit 1

echo "[1/5] ACR 생성"
az provider register -n Microsoft.ContainerRegistry --wait
az acr create -n "$ACR" -g "$RG" -l "$LOCATION" --sku Basic -o none
ACR_ID=$(az acr show -n "$ACR" --query id -o tsv)

echo "[2/5] Container App이 ACR에서 이미지를 받을 권한"
az containerapp identity assign -n "$APP" -g "$RG" --system-assigned -o none
APP_PID=$(az containerapp show -n "$APP" -g "$RG" --query identity.principalId -o tsv)
az role assignment create --assignee-object-id "$APP_PID" --assignee-principal-type ServicePrincipal \
  --role AcrPull --scope "$ACR_ID" -o none
az containerapp registry set -n "$APP" -g "$RG" --server "$ACR.azurecr.io" --identity system -o none

echo "[3/5] GitHub Actions용 관리 ID와 권한"
az identity create -n "$IDENTITY" -g "$RG" -l "$LOCATION" -o none
CLIENT_ID=$(az identity show -n "$IDENTITY" -g "$RG" --query clientId -o tsv)
GH_PID=$(az identity show -n "$IDENTITY" -g "$RG" --query principalId -o tsv)
az role assignment create --assignee-object-id "$GH_PID" --assignee-principal-type ServicePrincipal \
  --role Contributor --scope "/subscriptions/$SUB_ID/resourceGroups/$RG" -o none

echo "[4/5] GitHub OIDC 신뢰 등록"
# 2026-07-15 이후 생성된 저장소는 subject에 소유자/저장소 ID가 포함됨
if [[ $CREATED > 2026-07-15 ]]; then
  SUBJECT="repo:$OWNER@$OWNER_ID/$NAME@$REPO_ID:ref:refs/heads/main"
else
  SUBJECT="repo:$OWNER/$NAME:ref:refs/heads/main"
fi
SUBJECT=${SUBJECT_OVERRIDE:-$SUBJECT}
echo "  subject: $SUBJECT"
az identity federated-credential create --name github-main --identity-name "$IDENTITY" -g "$RG" \
  --issuer https://token.actions.githubusercontent.com --subject "$SUBJECT" \
  --audiences api://AzureADTokenExchange -o none

echo "[5/5] GitHub 변수 등록 및 포트 변경(80 -> 8080)"
gh variable set AZURE_CLIENT_ID --repo "$REPO" --body "$CLIENT_ID"
gh variable set AZURE_TENANT_ID --repo "$REPO" --body "$TENANT_ID"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$REPO" --body "$SUB_ID"
gh variable set ACR_NAME --repo "$REPO" --body "$ACR"
gh variable set RESOURCE_GROUP --repo "$REPO" --body "$RG"
gh variable set APP_NAME --repo "$REPO" --body "$APP"
gh variable set CONTAINER_NAME --repo "$REPO" --body "$CONTAINER"
az containerapp ingress update -n "$APP" -g "$RG" --target-port 8080 -o none

echo "완료. 이제 main에 push하면 배포됩니다."
