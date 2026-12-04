# Cloud Run deployment (Terraform)

Deploys the API as a **public** (unauthenticated) Cloud Run service, with:

- Artifact Registry Docker repo for the image
- Dedicated runtime service account (no project roles)
- Secret Manager secrets for `ANONYMIZER_ENCRYPT_KEY` and `ANONYMIZER_HASH_SALT` (auto-generated)
- `/health` startup + liveness probes, sized for the spaCy `en_core_web_lg` model load
- `allUsers` → `roles/run.invoker` so anyone can call it

## First deploy

The service needs an image to exist before it can be created, so the first run is three steps.

```bash
cd infra/gcp
cp terraform.tfvars.example terraform.tfvars   # set project_id
terraform init

# 1. Create APIs + registry only
terraform apply \
  -target=google_project_service.services \
  -target=google_artifact_registry_repository.this

# 2. Build (linux/amd64) and push the image with Cloud Build, from the repo root
cd ../..
gcloud builds submit --project YOUR_PROJECT --timeout=30m \
  --tag us-central1-docker.pkg.dev/YOUR_PROJECT/pii-anonymizer/pii-anonymizer-api:latest .

# 3. Create everything else
cd infra/gcp
terraform apply
terraform output service_url
```

## Redeploying a new version

Push a new tag and point Terraform at it:

```bash
gcloud builds submit --timeout=30m --tag us-central1-docker.pkg.dev/YOUR_PROJECT/pii-anonymizer/pii-anonymizer-api:v2 .
terraform apply -var image_tag=v2
```

Use a fresh tag each time. Re-pushing `:latest` won't trigger a new revision because the Terraform config doesn't change.

## Notes

- **Lock file:** commit the `.terraform.lock.hcl` that `terraform init` creates so provider versions stay pinned.
- **Cloud Build 403 on push:** newer projects run builds as the Compute Engine default SA. Grant it `roles/artifactregistry.writer` (and `roles/logging.logWriter`) if the push is denied.
- **Cost/abuse:** the endpoint is open to the internet. `max_instances` (default 3) caps spend. Put Cloud Armor or API Gateway in front if you need rate limiting or keys.
- **Cold starts:** with `min_instances = 0`, the first request after idle waits for the model to load (~10–30s). Set `min_instances = 1` to avoid that (you pay for an always-on instance).
- **Org policy:** if your org enforces *Domain Restricted Sharing* (`iam.allowedPolicyMemberDomains`), the `allUsers` binding will be rejected. Ask for an exception, or replace the IAM member resource with `invoker_iam_disabled = true` on the service.
- **Secrets in state:** the generated key and salt live in Terraform state, so use a protected backend (see the commented `gcs` backend in `versions.tf`).
- **Destroy:** `deletion_protection` defaults to `true`. Apply with `-var deletion_protection=false` before running `terraform destroy`.
