# Autonomous AI/ML Job Scraping, Lead Intelligence & Outreach Engine — Production Build Guide

Files in this delivery package:

| **File**                  | **What it is**                                                                                                              |
| ------------------------------- | --------------------------------------------------------------------------------------------------------------------------------- |
| `JOB SCRAPPER.json`           | Scraper & Multi-Source Ingestion workflow — standardizes, filters, batches, and dispatches leads.                                |
| `LEAD GENERATION.json`        | Lead Intake & Execution workflow — validates, enriches, scores, drafts personalized pitches via Gemini, and stages Gmail drafts. |
| `error-handler-workflow.json` | Global sub-workflow capturing execution exceptions, writing to Postgres`error_log`, and routing Slack ops alerts.               |
| `database-schema.sql`         | Production PostgreSQL / Supabase schema (run once against the database before starting runs).                                     |
| `IMPLEMENTATION_GUIDE.md`     | This architectural and operational specification.                                                                                 |

## 1. System Architecture

The pipeline consists of two decoupled, resilient workflows: an **Ingestion Scraper** and an **Intake Execution Engine**.

```
[SCHEDULE / MANUAL TRIGGER]
             │
             ▼
   TRUNCATE / WIPE LOGS (Testing / Reset)
             │
 ┌───────────┼───────────────────────────┐
 ▼           ▼                           ▼
[RemoteOK] [Jobicy]                [HN Algolia API]
 │           │                           │
 ▼           ▼                           ▼
[Normalize] [Normalize]             [Normalize Top-Level]
 └───────────┼───────────────────────────┘
             │
             ▼
      [Merge All Sources]
             │
             ▼
   [Filter Target Roles] (AI/ML Keyword match + Senior title exclusion)
             │
             ▼
  [Deduplicate & Deep Filter] (HTML entity decode + Cross-source unique key)
             │
             ▼
   [Build Outbound Payload]
             │
             ▼
    [Loop Over Items] (Batch Size: 3) ◄───────────────────────────────────┐
             │                                                             │
     ┌───────┴───────────────────────────────┐                             │
  (done)                                  (loop)                           │
     │                                       │                             │
     ▼                                       ├──> [Insert Postgres Queue]  │
[Build Review Summary]                       │                             │
     │                                       └──> [Dispatch to Webhook]    │
     ▼                                                     │               │
[Slack Consolidated Review]                                ▼               │
                                              [Wait 2s-3s Between Batches]─┘
                                                           │
                                                           ▼
                                            [WEBHOOK: /webhook/lead-intake]
                                                           │
                                            [Verify Signature & Build Event ID]
                                                           │
                                            [Validate Lead Fields] ──[invalid]──> [Log Invalid Lead]
                                                           │
                                            [Check Duplicate Event] ──[exists]──> [NoOp Duplicate Skip]
                                                           │
                                            [Insert Processed Event & Lead]
                                                           │
                                            [Apollo.io Enrichment / Fallback]
                                                           │
                                            [Gemini 1.5 Pitch Generation]
                                                           │
                                            [Create Gmail Draft + Resume Attachment]
                                                           │
                                            [Slack AE Notification & Postgres Audit Log]
```

## 2. Node-by-Node Implementation & Wiring Index

### Workflow 1: `JOB SCRAPPER`

| **Node Name**                    | **Node Type** | **Parameters & Purpose**                                                             | **Upstream Node**               | **Downstream Node**       |
| -------------------------------------- | ------------------- | ------------------------------------------------------------------------------------------ | ------------------------------------- | ------------------------------- |
| **Manual Trigger**               | `manualTrigger`   | Manual test runner.                                                                        | *None*                              | `Wipe Previous Test Events`   |
| **Schedule Trigger**             | `scheduleTrigger` | Cron runner (e.g., runs every morning at 08:00 AM).                                        | *None*                              | `Wipe Previous Test Events`   |
| **Wipe Previous Test Events**    | `postgres`        | Runs`TRUNCATE TABLE processed_events CASCADE;` for testing resets.                       | Triggers                              | HN, RemoteOK, Jobicy HTTP Nodes |
| **HN Find Latest Hiring Thread** | `httpRequest`     | Searches Algolia API for the latest Who is Hiring thread.                                  | `Wipe Previous Test Events`         | `HN Extract Thread ID`        |
| **HN Extract Thread ID**         | `code`            | Extracts`objectID` of the current month's hiring thread.                                 | `HN Find Latest Hiring Thread`      | `HN Fetch Thread Comments`    |
| **HN Fetch Thread Comments**     | `httpRequest`     | Fetches up to 1,000 top comments from the thread.                                          | `HN Extract Thread ID`              | `Normalize HN Comments`       |
| **Normalize HN Comments**        | `code`            | Identifies top-level comments, extracts AI/ML roles, and normalizes schema.                | `HN Fetch Thread Comments`          | `Merge All SOURCES` (Input 0) |
| **Fetch RemoteOK**               | `httpRequest`     | Queries`[https://remoteok.com/api?tag=ai](https://remoteok.com/api?tag=ai)`.             | `Wipe Previous Test Events`         | `Normalize RemoteOK`          |
| **Normalize RemoteOK**           | `code`            | Normalizes RemoteOK items; removes header legal artifacts and strips HTML.                 | `Fetch RemoteOK`                    | `Merge All SOURCES` (Input 1) |
| **Fetch Jobicy**                 | `httpRequest`     | Queries`[https://jobicy.com/api/v2/remote-jobs](https://jobicy.com/api/v2/remote-jobs)`. | `Wipe Previous Test Events`         | `Normalize Jobicy`            |
| **Normalize Jobicy**             | `code`            | Flattens`jobs` array; maps fields to standardized keys.                                  | `Fetch Jobicy`                      | `Merge All SOURCES` (Input 2) |
| **Merge All SOURCES**            | `merge`           | Combines outputs from all three normalization branches into a single stream.               | Normalization nodes                   | `Filter Target Roles`         |
| **Filter Target Roles**          | `code`            | Matches 0-1 YOE target keywords; drops titles containing senior/lead keywords.             | `Merge All SOURCES`                 | `Deduplicate & Deep Filter`   |
| **Deduplicate & Deep Filter**    | `code`            | Decodes HTML entities, removes spam/job-seeker posts, dedupes by`company::title`.        | `Filter Target Roles`               | `Build Outbound Payload`      |
| **Build Outbound Payload**       | `code`            | Formats payload structure ensuring`company` and `title` fallback safety.               | `Deduplicate & Deep Filter`         | `Loop Over Items`             |
| **Loop Over Items**              | `splitInBatches`  | Limits throughput to batches of 3 items to avoid pool exhaustion.                          | `Build Outbound Payload` & `Wait` |                                 |

**loop:** `Insert Batch`, `Dispatch`

**done:** `Build Review Summary`

| **Insert Batch Into Postgres Queue** | `postgres`    | Logs the batch into Postgres (`leads` table queue).              | `Loop Over Items` (loop)  | *Terminates or parallel sync*      |
| ------------------------------------------ | --------------- | ------------------------------------------------------------------ | --------------------------- | ------------------------------------ |
| **DISPATCH TO THE WEBHOOK**          | `httpRequest` | Sends POST payload with`x-lead-secret` to the intake webhook.    | `Loop Over Items` (loop)  | `Wait 3s Between Batches`          |
| **Wait 3s Between Batches**          | `wait`        | Enforces a 2–3s cooling delay to clear active DB connections.     | `DISPATCH TO THE WEBHOOK` | Loops back to`Loop Over Items`     |
| **Build Review Summary**             | `code`        | Generates summary stats of processed roles once the loop finishes. | `Loop Over Items` (done)  | `Slack Notify Consolidated Review` |
| **Slack Notify Consolidated Review** | `slack`       | Sends high-level run confirmation message to`#job-scraping-ops`. | `Build Review Summary`    | *End of workflow*                  |

### Workflow 2: `LEAD GENERATION` (Intake Engine)

| **Node Name**                         | **Node Type**  | **Parameters & Purpose**                                      | **Upstream Node**               | **Downstream Node**                |
| ------------------------------------------- | -------------------- | ------------------------------------------------------------------- | ------------------------------------- | ---------------------------------------- |
| **New Lead Webhook**                  | `webhook`          | Listens for`POST /webhook/lead-intake`.                           | *External Caller*                   | `Immediate Ack` & `Verify Signature` |
| **Immediate Ack**                     | `respondToWebhook` | Returns HTTP`202 Accepted` immediately so callers don't time out. | `New Lead Webhook`                  | *End*                                  |
| **Verify Signature & Build Event ID** | `code`             | Computes idempotency key`sha256(email + company + title)`.        | `New Lead Webhook`                  | `Validate Lead Fields`                 |
| **Validate Lead Fields**              | `code`             | Checks for present`email`, `company`, and `title`.            | `Verify Signature & Build Event ID` | `IF Valid Lead`                        |
| **IF Valid Lead**                     | `if`               | Validates presence of mandatory fields.                             | `Validate Lead Fields`              |                                          |

**true:** `Check Duplicate Event`

**false:** `Log Invalid Lead`

| **Log Invalid Lead**      | `postgres` | Appends rejected raw payloads to`error_log` for review.   | `IF Valid Lead` (false) | *End*             |
| ------------------------------- | ------------ | ----------------------------------------------------------- | ------------------------- | ------------------- |
| **Check Duplicate Event** | `postgres` | Runs`SELECT 1 FROM processed_events WHERE event_id = $1`. | `IF Valid Lead` (true)  | `IF Is Duplicate` |
| **IF Is Duplicate**       | `if`       | Checks if event was already recorded in database.           | `Check Duplicate Event` |                     |

**true:** `NoOp Duplicate Skip`

**false:** `Insert Processed Event`

| **NoOp Duplicate Skip**           | `noOp`                 | Drops already-handled events safely.                                           | `IF Is Duplicate` (true)     | *End*                           |
| --------------------------------------- | ------------------------ | ------------------------------------------------------------------------------ | ------------------------------ | --------------------------------- |
| **Insert Processed Event**        | `postgres`             | Writes`event_id` into `processed_events` using `ON CONFLICT DO NOTHING`. | `IF Is Duplicate` (false)    | `Apollo Enrich Person`          |
| **Apollo Enrich Person**          | `httpRequest`          | Matches hiring manager/recruiter contacts (`POST /v1/people/match`).         | `Insert Processed Event`     | `Generate Outreach (Gemini)`    |
| **Generate Outreach (Gemini)**    | `httpRequest`          | Calls Google Gemini 1.5 to craft tailored email pitch.                         | `Apollo Enrich Person`       | `Create Gmail Draft`            |
| **Create Gmail Draft**            | `gmail`                | Creates a Gmail draft containing pitch, subject, and attached resume.          | `Generate Outreach (Gemini)` | `Final Audit Log & Slack Alert` |
| **Final Audit Log & Slack Alert** | `postgres` / `slack` | Marks lead as`completed` in Postgres and sends notification to Slack.        | `Create Gmail Draft`         | *End of workflow*               |

## 3. Database Schema & Connection Setup

Run the following SQL in your PostgreSQL/Supabase SQL Editor before running the workflows:

SQL

```
CREATE TABLE IF NOT EXISTS processed_events (
    event_id VARCHAR(64) PRIMARY KEY,
    workflow_name VARCHAR(100) NOT NULL,
    source VARCHAR(50) NOT NULL,
    status VARCHAR(20) DEFAULT 'processing',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS leads (
    id SERIAL PRIMARY KEY,
    event_id VARCHAR(64) REFERENCES processed_events(event_id) ON DELETE SET NULL,
    company VARCHAR(255) NOT NULL,
    title VARCHAR(255) NOT NULL,
    location VARCHAR(255),
    job_url TEXT,
    email VARCHAR(255),
    source VARCHAR(50),
    description TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS error_log (
    id SERIAL PRIMARY KEY,
    workflow_name VARCHAR(100),
    node_name VARCHAR(100),
    severity VARCHAR(20),
    error_message TEXT,
    context JSONB,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_processed_events_created ON processed_events(created_at);
CREATE INDEX IF NOT EXISTS idx_leads_company ON leads(company);
```

### Connection Pool Configuration (Resolving `EMAXCONNSESSION`)

To prevent exhausting connection limits:

- In your n8n **Postgres Credentials**, change the port from direct session mode (`5432`) to transaction pool mode:

  Plaintext

  ```
  Port: 6543
  ```
- For Supabase connections, use the pooler host string (e.g., `aws-0-[region].pooler.supabase.com`).
- In your scraper loop, always maintain a **Batch Size of 3** paired with a **Wait of 2–3 seconds**.

## 4. API Credentials Configuration

| **Integration**           | **Type in n8n**            | **Setup Location & Requirements**                                                                                                                                                                          |
| ------------------------------- | -------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **PostgreSQL / Supabase** | `postgres`                     | Use pooler port`6543`. Enable SSL (`require` or `allow-unauthorized` depending on environment).                                                                                                            |
| **Google Gemini API**     | `Header Auth` / `Query Auth` | API key from Google AI Studio (`x-goog-api-key: YOUR_KEY`).                                                                                                                                                    |
| **Gmail**                 | `gmailOAuth2`                  | Google Cloud Console project with Gmail API enabled; OAuth scopes:`[https://www.googleapis.com/auth/gmail.compose](https://www.googleapis.com/auth/gmail.compose)`. Authenticate a dedicated outreach mailbox. |
| **Slack App**             | `slackOAuth2Api`               | Slack App Bot User OAuth Token with scopes:`chat:write`, `chat:write.public`, `channels:read`.                                                                                                             |
| **Apollo.io**             | `Header Auth`                  | Apollo Settings$\rightarrow$ Integrations $\rightarrow$ API Keys. Send as `X-Api-Key`.                                                                                                                     |

## 5. Deployment & Execution Runbook

1. **Database Initialization:** Run the `database-schema.sql` script in Supabase SQL Editor.
2. **Credential Assignment:** Connect your Postgres credentials across all DB nodes and authenticate Google OAuth2 for Gmail.
3. **Set Environment Variables:** Configure `x-lead-secret` and your webhook intake URL in the Scraper settings.
4. **Scraper Loop Verification:**
   - Confirm `Loop Over Items` is configured with **Batch Size: 3**.
   - Confirm `Wait 3s Between Batches` feeds directly back into the left input of `Loop Over Items`.
   - Confirm `Build Outbound Payload` includes the fallback:

     JavaScript

     ```
     company: $json.company || $json.company_name || 'Tech Startup'
     ```
5. **Execute Pipeline:**
   - Trigger `JOB SCRAPPER` manually or wait for the scheduled cron run.
   - Jobs will ingest, normalize, filter, and stream through the loop into `/webhook/lead-intake`.
   - Open your outreach Gmail account to verify new drafts populated with personalized messages and attached resumes.
