# AWS AI Document Processing & Summarization

[![AWS](https://img.shields.io/badge/AWS-Serverless-FF9900?logo=amazonwebservices&logoColor=white)](https://aws.amazon.com/serverless/)
[![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)](https://www.python.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Project Status](https://img.shields.io/badge/status-active%20development-blue)](#project-status)

A scalable, event-driven AWS serverless API for automated document ingestion, processing, and AI-powered summarization.

The project is designed to accept documents through secure uploads, process them asynchronously, generate concise AI summaries, track every job throughout its lifecycle, and notify clients when results are ready.

> **Project status:** Active development. Phase 1 (secure document ingestion) is implemented: the upload-URL Lambda, validation rules, DynamoDB job records, unit tests, and Terraform for the `dev` and `prod` environments. The infrastructure for Phases 2 to 4 is in place: S3 events → SQS with a dead-letter queue and a consumer Lambda; text extraction and summarization with Claude on Amazon Bedrock; and a Step Functions workflow, the document API routes, Cognito authentication, and SNS notifications. AWS X-Ray tracing, a CloudWatch dashboard, and GitHub Actions CI/CD are also in place. The handler code for these phases is in progress.

## Table of Contents

- [Overview](#overview)
- [Project Goals](#project-goals)
- [Planned Architecture](#planned-architecture)
- [Target Features](#target-features)
- [Processing Workflow](#processing-workflow)
- [Planned API](#planned-api)
- [Technology Stack](#technology-stack)
- [Project Structure](#project-structure)
- [Roadmap](#roadmap)
- [Security](#security)
- [Getting Started](#getting-started)
- [Testing Strategy](#testing-strategy)
- [License](#license)
- [Author](#author)

## Overview

Traditional synchronous APIs are not ideal for document-processing workloads because extraction and AI summarization can take longer than a normal HTTP request. This project addresses that limitation with a loosely coupled, asynchronous architecture built on managed AWS services.

Clients will upload documents directly to Amazon S3 using short-lived pre-signed URLs. Events will then be placed on Amazon SQS and processed by AWS Lambda. AWS Step Functions will coordinate the workflow, Amazon DynamoDB will store job metadata and results, and Amazon CloudWatch will provide logs, metrics, and operational visibility.

The result is intended to be:

- **Scalable** — independent components can scale with workload demand.
- **Resilient** — queued jobs, retries, and failure handling reduce lost work.
- **Secure** — clients upload without receiving permanent AWS credentials.
- **Cost-aware** — serverless, pay-per-use services minimize idle infrastructure.
- **Observable** — processing state and failures can be monitored end to end.

## Project Goals

- Build a production-oriented serverless document-processing pipeline.
- Support secure and efficient direct-to-S3 uploads.
- Decouple document ingestion from long-running processing tasks.
- Generate useful AI summaries from uploaded documents.
- Expose clear APIs for upload creation, job tracking, and result retrieval.
- Apply least-privilege IAM permissions across all components.
- Add automated testing, Infrastructure as Code, and CI/CD.
- Keep the architecture extensible for future extraction and classification features.

## Planned Architecture

```mermaid
flowchart TD
    C[Client] --> A[Amazon API Gateway]
    A --> U[Upload Lambda]
    U --> S3[Amazon S3]
    S3 --> Q[Amazon SQS]
    Q --> O[Orchestrator Lambda]
    O --> SF[AWS Step Functions]
    SF --> P[Processing Lambdas]
    P --> AI[AI Summarization]
    SF --> DB[Amazon DynamoDB]
    SF --> N[Amazon SNS or SES]
    A --> R[Status Lambda]
    R --> DB
    P --> CW[Amazon CloudWatch]
    SF --> CW
```

## Target Features

| Feature | Description | Status |
|---|---|---|
| Secure direct uploads | Generate short-lived S3 pre-signed POST URLs so clients can upload without AWS credentials | Done |
| Asynchronous processing | Move document jobs through SQS instead of holding an HTTP connection open | In progress |
| Workflow orchestration | Coordinate validation, extraction, summarization, persistence, and notifications with Step Functions | In progress |
| AI-powered summarization | Produce concise summaries from extracted document text with Claude on Amazon Bedrock | In progress |
| Job status tracking | Store states such as `PENDING_UPLOAD`, `UPLOADED`, `QUEUED`, `PROCESSING`, `COMPLETED`, and `FAILED` in DynamoDB | In progress |
| Result retrieval API | Allow clients to retrieve processing metadata and generated summaries | In progress |
| Failure isolation | Use retries, timeouts, dead-letter queues, and structured error records | In progress |
| Notifications | Notify users or downstream systems when processing succeeds or fails | In progress |
| Observability | Add centralized logs, metrics, alarms, correlation IDs, and workflow tracing | In progress |
| File validation | Enforce supported file types, size limits, metadata validation, and safe object keys | Done |
| Idempotent processing | Prevent duplicate uploads or repeated events from creating duplicate work | Planned |
| Infrastructure as Code | Provision repeatable `dev` and `prod` environments with Terraform and S3 remote state | In progress |
| CI/CD automation | Run tests, security checks, packaging, and controlled deployments through GitHub Actions | In progress |

## Processing Workflow

1. A client requests an upload URL from the REST API.
2. API Gateway invokes the upload Lambda function.
3. The function validates the request, creates a document ID, stores initial metadata, and returns a short-lived S3 pre-signed POST (URL plus form fields).
4. The client uploads the document directly to the private S3 bucket.
5. The upload event is delivered to an SQS queue for reliable asynchronous processing.
6. A Lambda consumer starts the Step Functions state machine.
7. The workflow validates the document, extracts its text, and sends the content to the configured AI summarization service.
8. Processing status, metadata, errors, and the final summary are written to DynamoDB.
9. The client retrieves the result through the API, with optional completion notifications through SNS or SES.

## Planned API

The final endpoint names may evolve as the implementation grows.

| Method | Endpoint | Purpose |
|---|---|---|
| `POST` | `/documents/upload-url` | Create a document record and return a pre-signed upload URL |
| `GET` | `/documents/{document_id}` | Retrieve document metadata and current processing status |
| `GET` | `/documents/{document_id}/summary` | Retrieve the generated summary after processing completes |
| `POST` | `/documents/{document_id}/retry` | Retry an eligible failed job |
| `DELETE` | `/documents/{document_id}` | Delete a document and its stored metadata, subject to policy |

### `POST /documents/upload-url` (implemented)

Request:

```json
{
  "file_name": "report.pdf",
  "content_type": "application/pdf",
  "file_size": 482133
}
```

| Rule | Value |
|---|---|
| Supported types | `.pdf` (`application/pdf`), `.txt` (`text/plain`), `.docx` (`application/vnd.openxmlformats-officedocument.wordprocessingml.document`) |
| Content type | Must match the file extension |
| File size | 1 byte up to `MAX_UPLOAD_BYTES` (default 20 MiB); S3 rejects an upload whose size differs from `file_size` |
| File name | At most 255 characters, with no path separators, control characters, or leading dot. It is stored as metadata only and never used in the S3 key |
| S3 key | `uploads/{document_id}/source{extension}`, built only from server-generated values |

Response `201 Created`:

```json
{
  "document_id": "7d20f0b2-8a86-4eb5-9d21-0f5ec779c1c4",
  "status": "PENDING_UPLOAD",
  "upload_url": "https://example-bucket.s3.amazonaws.com/",
  "upload_method": "POST",
  "upload_fields": {
    "Content-Type": "application/pdf",
    "key": "uploads/7d20f0b2-8a86-4eb5-9d21-0f5ec779c1c4/source.pdf",
    "x-amz-algorithm": "AWS4-HMAC-SHA256",
    "x-amz-credential": "...",
    "x-amz-date": "...",
    "policy": "...",
    "x-amz-signature": "..."
  },
  "expires_in": 900
}
```

The client uploads the file with a `multipart/form-data` POST to `upload_url`. It sends every entry of `upload_fields` as a form field, followed by the file in a field named `file`. A POST policy is used instead of a pre-signed PUT so that S3 itself enforces the key, the content type, and the exact file size.

Errors use one schema:

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Content type 'text/plain' does not match extension '.pdf'; expected 'application/pdf'",
    "field": "content_type",
    "request_id": "c6af9ac6-7b61-11e6-9a41-93e8deadbeef"
  }
}
```

## Technology Stack

| Area | Technology | Responsibility |
|---|---|---|
| API | Amazon API Gateway | Public REST interface and request routing |
| Compute | AWS Lambda, Python | Serverless business logic and processing tasks |
| Object storage | Amazon S3 | Private storage for uploaded documents and generated artifacts |
| Messaging | Amazon SQS | Reliable buffering and workload decoupling |
| Orchestration | AWS Step Functions | Multi-step workflow coordination and retries |
| Database | Amazon DynamoDB | Job state, metadata, summaries, and error details |
| AI | Claude on Amazon Bedrock (`bedrock-mantle` endpoint) | Document summarization |
| Notifications | Amazon SNS | Completion and failure notifications |
| Authentication | AWS IAM (SigV4) or Amazon Cognito (JWT) | API access control |
| Monitoring | Amazon CloudWatch, AWS X-Ray | Logs, metrics, dashboards, alarms, and traces |
| Security | AWS IAM, S3 encryption | Least-privilege access and data protection |
| Automation | Terraform; GitHub Actions | Infrastructure provisioning and CI/CD |

## Project Structure

```text
.
├── src/doc_processing/            # Lambda code (deployed as one package)
│   ├── config.py                  # Settings loaded and validated from environment variables
│   ├── models.py                  # DocumentStatus and DocumentRecord
│   ├── validation.py              # Upload request validation rules
│   ├── keys.py                    # Document IDs and collision-safe S3 keys
│   ├── repository.py              # DynamoDB persistence
│   ├── storage.py                 # S3 pre-signed POST generation
│   ├── responses.py               # API responses and error schema
│   └── handlers/upload_url.py     # POST /documents/upload-url
├── .github/                       # GitHub Actions workflows, plan action, Dependabot
├── tests/unit/                    # pytest + moto unit tests
├── Infrastructure/
│   ├── bootstrap/                 # Remote-state bucket and GitHub Actions roles (apply once)
│   ├── modules/
│   │   ├── document_storage/      # Private, encrypted, TLS-only documents bucket
│   │   ├── document_table/        # DynamoDB documents table
│   │   ├── upload_api/            # HTTP API, upload Lambda, IAM role, log groups
│   │   ├── upload_queue/          # S3 → SQS notification, dead-letter queue, DLQ alarm
│   │   ├── upload_consumer/       # SQS consumer Lambda, IAM role, event source mapping
│   │   ├── document_processing/   # extract-text and summarize Lambdas, Bedrock access, error alarms
│   │   ├── python_layer/          # Lambda layer for third-party dependencies
│   │   ├── workflow/              # Step Functions state machine, SNS events topic, alarms
│   │   ├── documents_api/         # Status, summary, retry and delete routes (one Lambda each)
│   │   ├── auth/                  # Cognito user pool and app client for the JWT authorizer
│   │   ├── dashboard/             # CloudWatch dashboard for the API, queue, workflow and functions
│   │   └── github_oidc/           # GitHub OIDC provider, plan role, and one deploy role per environment
│   └── environments/
│       ├── dev/                   # tests/ holds Terraform tests with a mocked AWS provider
│       └── prod/
├── scripts/build_lambda_layer.py  # Builds the dependencies layer for Linux arm64
├── pyproject.toml                 # pytest and ruff configuration
└── requirements-dev.txt
```

## Roadmap

### Phase 0 — Foundation

- [x] Initialize the GitHub repository.
- [x] Add an MIT license and Python-focused `.gitignore`.
- [x] Configure the local AWS CLI development profile.
- [x] Create and validate the initial S3 development bucket.
- [x] Establish a least-privilege IAM development setup.
- [x] Bootstrap Terraform remote state (versioned, encrypted, TLS-only S3 bucket with native locking).

### Phase 1 — Secure Document Ingestion

- [x] Define the initial project structure and configuration layer.
- [x] Implement the pre-signed upload URL Lambda function.
- [x] Add document IDs and collision-safe S3 object keys.
- [x] Validate file type, extension, size, and request metadata.
- [x] Store initial upload records in DynamoDB.
- [x] Add unit tests for URL generation and validation rules.
- [x] Provision the ingestion resources (S3, DynamoDB, Lambda, HTTP API) with Terraform for `dev` and `prod`.

### Phase 2 — Event-Driven Processing

- [x] Publish S3 upload events to SQS.
- [x] Provision the SQS consumer Lambda (IAM, event source mapping with partial batch failures, concurrency limit).
- [ ] Implement the SQS consumer and job-state transitions.
- [x] Configure retry policies, visibility timeouts, and a dead-letter queue (with a CloudWatch alarm).
- [ ] Make processing idempotent against duplicate S3 and SQS events.
- [ ] Add structured logs and end-to-end correlation IDs.

### Phase 3 — Extraction and AI Summarization

- [x] Provision the extraction and summarization Lambdas, a dependencies layer, Bedrock (Claude) access, and error alarms.
- [x] Add lifecycle rules for extracted text and summaries.
- [ ] Extract text from supported document formats.
- [ ] Integrate the selected AI summarization provider.
- [ ] Support chunking and summary aggregation for large documents.
- [ ] Add prompt versioning and model configuration.
- [ ] Store summaries, processing metadata, and token or cost metrics.
- [ ] Handle unsupported, empty, encrypted, or corrupted documents.

### Phase 4 — Orchestration and Public API

- [x] Model the complete workflow with AWS Step Functions (retries, failure handling, status updates).
- [x] Provision the document-status, summary, retry and delete routes (one Lambda and IAM role each).
- [x] Add Cognito authentication with an API Gateway JWT authorizer, alongside IAM authorization, plus CORS.
- [x] Add completion and failure notifications through SNS.
- [ ] Implement document-status and summary-retrieval endpoints.
- [ ] Add consistent API responses and error schemas.
- [ ] Add authorization (per-user document ownership) and input validation for the new routes.

### Phase 5 — Production Readiness

- [ ] Define all cloud resources with Infrastructure as Code.
- [ ] Add unit, integration, and end-to-end tests.
- [x] Configure GitHub Actions: checks on every push, plans on pull requests, and deployments to `dev` and then `prod` after approval, with OIDC instead of stored AWS keys.
- [ ] Add security scanning (Terraform misconfigurations, dependencies, and leaked secrets) to CI.
- [x] Add a CloudWatch dashboard, alarms, and X-Ray tracing for the Lambda functions and the workflow.
- [ ] Instrument the handlers so that traces include their DynamoDB, S3, and Bedrock calls.
- [ ] Add encryption, retention policies, backups, and lifecycle rules.
- [ ] Run security, load, resilience, and cost tests.
- [ ] Publish architecture decisions, deployment instructions, and API documentation.

## Security

The project is being designed with the following security principles:

- Keep S3 buckets private and block public access.
- Use short-lived pre-signed URLs with limited permissions and expiration times.
- Apply least-privilege IAM roles to every Lambda function and AWS service.
- Encrypt data at rest and in transit.
- Never commit credentials, secrets, account IDs, or sensitive configuration.
- Give CI/CD short-lived AWS credentials through OIDC instead of stored access keys.
- Validate file metadata and enforce upload limits before processing.
- Protect public endpoints with authentication, authorization, and throttling.
- Record security-relevant events without logging document contents or secrets.

> This project is currently under active development and should not yet be used with sensitive or production data.

## Getting Started

### Prerequisites

- An AWS account
- AWS CLI v2
- Python 3.12+
- Terraform 1.16.x
- Git
- An AWS CLI profile with development permissions
- `curl` 7.75+ and `jq`, to call the API from the command line

### Clone the repository

```bash
git clone https://github.com/AhmadAdas21/AWS-AI-Document-Processing-Summarization.git
cd AWS-AI-Document-Processing-Summarization
```

### Create a virtual environment

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements-dev.txt
```

On Windows, activate the environment with `.venv\Scripts\activate` instead.

### Run the checks

```bash
python -m pytest        # unit tests (AWS is mocked with moto; no account needed)
ruff check . && ruff format --check .

# Terraform tests with a mocked AWS provider (no account needed)
cd Infrastructure/environments/dev && terraform init -backend=false && terraform test
```

### Deploy to AWS

All Terraform environments use the region `eu-central-1`. To change it, change `aws_region` in every environment and `region` in every `backend.tf`.

**1. Create the remote-state bucket (once per account):**

```bash
cd Infrastructure/bootstrap
terraform init
terraform apply
terraform output -raw state_bucket_name
```

**2. Deploy an environment (`dev` shown; `prod` works the same way):**

```bash
cd ../environments/dev
cp backend.hcl.example backend.hcl            # set bucket = the name printed in step 1
terraform init -backend-config=backend.hcl
terraform plan -out=tfplan
terraform apply tfplan
```

Terraform packages `src/` into the Lambda zip itself, so it needs no separate build step.

**3. Request an upload URL and upload a document:**

The route uses `AWS_IAM` authorization by default, so requests must be SigV4-signed. The caller also needs the `execute-api:Invoke` permission on the API.

```bash
eval "$(aws configure export-credentials --format env)"   # add --profile <name> if needed

RESPONSE=$(curl -s --aws-sigv4 "aws:amz:eu-central-1:execute-api" \
  --user "$AWS_ACCESS_KEY_ID:$AWS_SECRET_ACCESS_KEY" \
  ${AWS_SESSION_TOKEN:+-H "x-amz-security-token: $AWS_SESSION_TOKEN"} \
  -H "Content-Type: application/json" \
  -d "{\"file_name\":\"report.pdf\",\"content_type\":\"application/pdf\",\"file_size\":$(wc -c < report.pdf)}" \
  "$(terraform output -raw upload_url_endpoint)")
echo "$RESPONSE" | jq .

FORM=()
while IFS= read -r field; do FORM+=(--form-string "$field"); done \
  < <(echo "$RESPONSE" | jq -r '.upload_fields | to_entries[] | "\(.key)=\(.value)"')
curl -s -o /dev/null -w "%{http_code}\n" "${FORM[@]}" -F "file=@report.pdf" \
  "$(echo "$RESPONSE" | jq -r .upload_url)"     # 204 means the upload succeeded
```

The document record is now in the DynamoDB table (`terraform output documents_table_name`) with status `PENDING_UPLOAD`.

| Setting | dev | prod |
|---|---|---|
| Uploads, extracted text and summaries expire (`document_retention_days`) | after 30 days | never |
| DynamoDB point-in-time recovery and deletion protection | off | on |
| Bucket `force_destroy` | on | off |
| Log retention | 7 days | 90 days |

Override any of these in `terraform.tfvars` (see `terraform.tfvars.example`).

### Upload events and the consumer Lambda (Phase 2)

Every object created under `uploads/` sends an S3 event to the `<prefix>-upload-events` SQS queue. A message that fails processing 5 times moves to `<prefix>-upload-events-dlq`, and a CloudWatch alarm fires as soon as the DLQ is not empty.

The consumer Lambda is **disabled by default** (`enable_upload_consumer = false`) until its handler exists. Until then, events wait in the queue for up to 4 days. To deploy it:

1. Write the handler at `src/doc_processing/handlers/upload_consumer.py` (or set `upload_consumer_handler`).
2. Set `enable_upload_consumer = true` in `terraform.tfvars`.
3. Run `terraform apply`.

Contract for the handler:

| Item | Value |
|---|---|
| Handler | `doc_processing.handlers.upload_consumer.handler` |
| Trigger | SQS batches of up to 10 messages; at most 5 concurrent invocations |
| Message body | An S3 event notification as JSON: `{"Records": [{"eventName": "ObjectCreated:Post", "s3": {"bucket": {"name": ...}, "object": {"key": ..., "size": ...}}}]}`. The object key is URL-encoded |
| Test message | When the notification is created, S3 sends one `{"Event": "s3:TestEvent", ...}` message, which the handler must ignore |
| Return value | `{"batchItemFailures": [{"itemIdentifier": "<messageId>"}]}`, listing only the messages that failed. Raising an exception retries the whole batch |
| Timeout | 30 s (the queue's visibility timeout is 6× this value) |
| Environment | `DOCUMENTS_BUCKET`, `DOCUMENTS_TABLE`, `UPLOAD_PREFIX` |
| IAM permissions | `dynamodb:GetItem` and `dynamodb:UpdateItem` on the documents table; `s3:GetObject` (and so `HeadObject`) on `uploads/*` |
| Delivery | At least once: the same event can arrive more than once, so processing must be idempotent |

### Text extraction and summarization (Phase 3)

Two Lambda functions handle Phase 3, and the Step Functions workflow from Phase 4 invokes them. Both are **disabled by default** (`enable_document_processing = false`) until their handlers exist.

```text
uploads/<id>/source.*  --extract-text-->  extracted/<id>/...
extracted/<id>/...     --summarize----->  summaries/<id>/...  (and the DynamoDB record)
```

| Item | `extract-text` | `summarize` |
|---|---|---|
| Handler | `doc_processing.handlers.extract_text.handler` | `doc_processing.handlers.summarize.handler` |
| Timeout / memory | 120 s / 1024 MB | 300 s / 512 MB |
| Reads | `s3:GetObject` on `uploads/*` | `s3:GetObject` on `extracted/*` |
| Writes | `s3:PutObject` on `extracted/*` | `s3:PutObject` on `summaries/*` |
| DynamoDB | `GetItem` and `UpdateItem` | `GetItem` and `UpdateItem` |
| AI | none | `bedrock-mantle:CreateInference` (Claude in Amazon Bedrock) |
| Environment | `DOCUMENTS_BUCKET`, `DOCUMENTS_TABLE`, `UPLOAD_PREFIX`, `EXTRACTED_PREFIX`, `SUMMARIES_PREFIX` | Same as `extract-text`, plus `BEDROCK_MODEL_ID` and `SUMMARY_MAX_OUTPUT_TOKENS` |
| Alarm | Any error in 5 minutes | Any error in 5 minutes |

**Claude on Amazon Bedrock.** The summarizer calls Claude through the Messages API on the `bedrock-mantle` endpoint, `https://bedrock-mantle.<region>.api.aws/anthropic/v1/messages`. The model is set by `bedrock_model_id` (default `anthropic.claude-opus-5-5`; other IDs include `anthropic.claude-sonnet-5-5` and `anthropic.claude-haiku-5-5`). Before the first call, check in the AWS console (Amazon Bedrock → Model access) that the account has access to the chosen model in `eu-central-1`. The IAM policy allows the `bedrock-mantle` endpoint only, not `bedrock-runtime`.

**Third-party dependencies (Lambda layer).** Libraries such as PDF and DOCX parsers and the Anthropic SDK go in a Lambda layer:

1. List the libraries in a requirements file, for example `requirements-lambda.txt`.
2. Build the layer for Linux arm64. This works from Windows too, because only prebuilt wheels are used:

   ```bash
   python scripts/build_lambda_layer.py --requirements requirements-lambda.txt \
     --output Infrastructure/environments/dev/.build/processing_layer
   ```

3. Set `enable_processing_layer = true`, then `enable_document_processing = true`, and run `terraform apply`.

Rebuild the layer whenever the requirements change; Terraform publishes a new layer version when the content changes.

### Workflow, document API and authentication (Phase 4)

**Workflow.** The state machine `<prefix>-document-processing` is a Standard workflow. It is created together with the Phase 3 functions (`enable_document_processing = true`).

```text
MarkProcessing → ExtractText → Summarize → MarkCompleted → NotifyCompleted
      └─────────────┴─────────────┴──→ MarkFailed → NotifyFailed → DocumentFailed
```

| Item | Value |
|---|---|
| Who starts it | The upload consumer, with `states:StartExecution` and `STATE_MACHINE_ARN` set in its environment. The retry route can also start it |
| Input | `{"document_id": "<uuid>"}`. Using the document ID as the execution name makes duplicate events harmless: Step Functions rejects a second execution with the same name (`ExecutionAlreadyExists`) |
| Status updates | The workflow writes them itself, directly to DynamoDB: `PROCESSING` (with `execution_arn` and `processing_attempts`), then `COMPLETED` (`completed_at`) or `FAILED` (`error`, `error_details`) |
| Payload to `extract-text` | `{"document_id", "execution_id"}` |
| Payload to `summarize` | `{"document_id", "execution_id", "extract": <what extract-text returned>}` |
| Retries | Transient Lambda errors are retried up to 6 times. An exception class named **`RetryableError`** (for example, model throttling) is retried up to 3 times with backoff. Any other exception marks the document `FAILED`, and its class name is stored in `error` |
| Notifications | SNS topic `<prefix>-document-events`, with the message `{"document_id", "status"[, "error"]}` and a `status` message attribute that subscribers can filter on. Add email subscribers with `notification_emails`; each must confirm by email |
| Logs and alarms | Errors are logged without execution data, so no document content reaches the logs. Alarms fire on failed or timed-out executions |

**Document routes.** These are disabled by default (`enable_documents_api = false`). Each route has its own Lambda function and IAM role:

| Route | Handler | Permissions |
|---|---|---|
| `GET /documents/{document_id}` | `doc_processing.handlers.get_document.handler` | `dynamodb:GetItem` |
| `GET /documents/{document_id}/summary` | `doc_processing.handlers.get_summary.handler` | `dynamodb:GetItem`, `s3:GetObject` on `summaries/*` |
| `POST /documents/{document_id}/retry` | `doc_processing.handlers.retry_document.handler` | `dynamodb:GetItem` and `UpdateItem`, `states:StartExecution` |
| `DELETE /documents/{document_id}` | `doc_processing.handlers.delete_document.handler` | `dynamodb:GetItem` and `DeleteItem`; `s3:ListBucket` and `s3:DeleteObject` on the three prefixes; `states:StopExecution` |

The path parameter arrives in `event["pathParameters"]["document_id"]`. All route functions get `DOCUMENTS_BUCKET`, `DOCUMENTS_TABLE`, the three prefixes, and `STATE_MACHINE_ARN`. A retry must use a new execution name, such as `<document_id>-retry-<timestamp>`.

**Authentication.** `api_authorization_type` applies to every route:

| Value | How clients authenticate |
|---|---|
| `AWS_IAM` (default) | SigV4-signed requests, as in the `curl` example above |
| `JWT` | A Cognito token in `Authorization: Bearer <token>`. Setting it creates the user pool and app client |
| `NONE` | No authentication; use only for local experiments |

With `JWT`, create a user and get a token like this. `USER_PASSWORD_AUTH` is enabled in `dev` only (`cognito_allow_password_auth`):

```bash
POOL=$(terraform output -raw cognito_user_pool_id)
CLIENT=$(terraform output -raw cognito_client_id)
aws cognito-idp admin-create-user --user-pool-id "$POOL" --username you@example.com --message-action SUPPRESS
aws cognito-idp admin-set-user-password --user-pool-id "$POOL" --username you@example.com --password '<a strong password>' --permanent
TOKEN=$(aws cognito-idp initiate-auth --client-id "$CLIENT" --auth-flow USER_PASSWORD_AUTH \
  --auth-parameters USERNAME=you@example.com,PASSWORD='<a strong password>' \
  --query 'AuthenticationResult.IdToken' --output text)
curl -H "Authorization: Bearer $TOKEN" "$(terraform output -raw api_endpoint)/documents/<document_id>"
```

With JWT, a handler can read the caller's identity from `event["requestContext"]["authorizer"]["jwt"]["claims"]["sub"]`. Store it on the document record to enforce per-user ownership. When `cors_allowed_origins` is set, it applies to both the API and the bucket.

### Tracing and dashboard (Phase 5)

Both are **enabled by default** and need no handler changes. Turn them off with `enable_tracing = false` or `enable_dashboard = false`.

**Dashboard.** `<prefix>-overview` shows the API, the upload queue, the Lambda functions, DynamoDB, the state of every alarm, and the latest errors from the function logs. Rows for the workflow and the pipeline functions appear once those features are enabled. To get its link:

```bash
terraform output -raw dashboard_url
```

To see which document an error belongs to, log it with `extra={"document_id": ..., "request_id": ...}`, as `upload_url.py` does. The "Latest errors" table reads those two fields.

**Tracing.** Every Lambda function and the Step Functions workflow send traces to AWS X-Ray. View them in the CloudWatch console, under X-Ray traces. What to expect:

- **One trace per part of the flow.** The upload request and the later processing of the file are separate traces, because S3 event notifications carry no trace context. Use `document_id` in the logs to connect them.
- **No API Gateway segment.** HTTP APIs do not support X-Ray, so an API trace starts at the Lambda function.
- **No DynamoDB, S3, or Bedrock calls from the handlers yet.** These appear only after the handler code is instrumented. Use OpenTelemetry for this: the X-Ray SDK has been in maintenance mode since February 2026.
- **Not every request is traced.** Lambda samples 1 request per second plus 5% of the rest, and this rate can't be changed.

**Cost.** The CloudWatch free tier covers 3 dashboards of up to 50 metrics each, and 100,000 recorded traces a month. With every feature enabled, this dashboard uses 50 metrics, so adding one more goes over that limit. The "Latest errors" table runs a Logs Insights query whenever the dashboard loads or refreshes, and the data it scans counts toward CloudWatch Logs usage.

### CI/CD with GitHub Actions (Phase 5)

| Workflow | Runs on | What it does |
|---|---|---|
| `CI` (`ci.yml`) | Every push except to `main`, pull requests from forks, and before every deployment | `ruff`, `pytest`, `terraform fmt`, `validate`, and the mocked `terraform test`. Needs no AWS access |
| `Terraform plan` (`terraform-plan.yml`) | Pull requests into `main` | Read-only plans of `dev` and `prod`. The list of changes appears in the run summary |
| `Deploy` (`deploy.yml`) | Pushes to `main`, or started by hand | CI → apply `dev` → plan `prod` → wait for approval → apply `prod` |

GitHub signs in to AWS with OIDC, so the repository holds no AWS keys. Bootstrap creates three roles:

| Role | Who can use it | Permissions |
|---|---|---|
| `ai-doc-github-plan` | Pull requests from branches of this repository, and runs on `main` | `ReadOnlyAccess`, without document contents, table items, queue messages, logs, or Cognito users |
| `ai-doc-github-deploy-dev` | Jobs in the `dev` GitHub environment | `PowerUserAccess`, plus IAM for the `ai-doc-dev-*` roles only. Denied the `prod` state and the `ai-doc-prod-*` resources |
| `ai-doc-github-deploy-prod` | Jobs in the `prod` GitHub environment | The same, for `prod` |

Neither deploy role can delete the state bucket, change its settings, or delete old state versions.

**One-time setup.** Run these from the repository root with the AWS CLI and `gh` signed in.

1. Create the roles. If the account already has the `token.actions.githubusercontent.com` identity provider, set `create_github_oidc_provider = false` first.

   ```bash
   cd Infrastructure/bootstrap
   terraform init && terraform apply
   ```

2. Store the role ARNs and the state bucket as repository variables. They are not committed, because they contain the account ID.

   ```bash
   gh variable set TF_STATE_BUCKET --body "$(terraform output -raw state_bucket_name)"
   gh variable set AWS_PLAN_ROLE_ARN --body "$(terraform output -raw github_plan_role_arn)"
   ARNS=$(terraform output -json github_deploy_role_arns)
   gh variable set AWS_DEV_DEPLOY_ROLE_ARN --body "$(echo "$ARNS" | python -c "import json,sys; print(json.load(sys.stdin)['dev'])")"
   gh variable set AWS_PROD_DEPLOY_ROLE_ARN --body "$(echo "$ARNS" | python -c "import json,sys; print(json.load(sys.stdin)['prod'])")"
   cd ../..
   ```

   Set `AWS_REGION` only if you change the region.

3. Store each environment's settings, meaning the contents of its `terraform.tfvars`, as a secret. Without a secret, the workflow uses the variable defaults, which turn every feature switch off.

   ```bash
   gh secret set DEV_TFVARS < Infrastructure/environments/dev/terraform.tfvars
   gh secret set PROD_TFVARS < Infrastructure/environments/prod/terraform.tfvars
   ```

4. Create the GitHub environments. Both deploy only from `main`, and `prod` waits for your approval:

   ```bash
   for env in dev prod; do
     if [ "$env" = prod ]; then REVIEWERS="\"reviewers\": [{\"type\": \"User\", \"id\": $(gh api user --jq .id)}],"; else REVIEWERS=""; fi
     echo "{ $REVIEWERS \"deployment_branch_policy\": {\"protected_branches\": false, \"custom_branch_policies\": true} }" |
       gh api -X PUT "repos/{owner}/{repo}/environments/$env" --input -
     gh api -X POST "repos/{owner}/{repo}/environments/$env/deployment-branch-policies" -f name=main -f type=branch
   done
   ```

**How a deployment works.** Once a pull request is merged, `Deploy` runs CI and then applies `dev`. Next it plans `prod`, and the `Plan prod` summary lists every resource that will change. The `prod` job then waits for approval (in the run, choose **Review deployments**). After approval, it plans again and stops if the list of changes differs from the one that was reviewed. Only then does it apply.

**Notes.**

- **The logs are public, because the repository is.** The workflows never print plan values or resource IDs. They also mask the account ID and every email address in the tfvars secrets.
- **Code changes take effect after a merge.** A change to `src/` reaches the Lambda functions through the next `Deploy` run, because Terraform zips `src/` during the plan. The zip gets the same hash on Windows and Linux, so a local apply and a CI apply don't keep updating each other's functions. The first apply after this change still updates every function once.
- **The layer builds itself.** If `requirements-lambda.txt` exists, the workflow builds the layer before planning.
- **Both environments share one AWS account.** The deny rules cover named resources, but not API Gateway or Cognito, whose IDs are generated, and a deploy role can still give its own Lambda roles any permission. For full isolation, use a separate account for `prod`.
- **Pull requests from forks and Dependabot get no AWS access.** They run only the `CI` checks.

## Testing Strategy

The planned quality pipeline includes:

- **Unit tests** for validation, state transitions, S3 keys, and service adapters.
- **Integration tests** for S3, SQS, Lambda, DynamoDB, and Step Functions interactions.
- **Contract tests** for API request and response schemas.
- **End-to-end tests** covering upload, processing, summary generation, and result retrieval.
- **Failure-path tests** for duplicate events, throttling, timeouts, retries, and dead-letter handling.
- **Static checks** for formatting, linting, type safety, dependency risks, and leaked secrets.

## License

This project is licensed under the [MIT License](LICENSE).

## Author

**Ahmad Adas**

- GitHub: [@AhmadAdas21](https://github.com/AhmadAdas21)

---

If this project is useful to you, consider giving the repository a star and following its progress.
