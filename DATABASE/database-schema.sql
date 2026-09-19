-- ============================================================================
-- AI Lead Intelligence & Outreach - Database Schema
-- Target: PostgreSQL 14+
-- One database per client deployment (see IMPLEMENTATION_GUIDE.md, Section 5
-- "Client data isolation"). Run this whole file once against a fresh DB.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";  -- for gen_random_uuid()

-- ----------------------------------------------------------------------------
-- processed_events: idempotency ledger. One row per inbound webhook event.
-- The (event_id) unique constraint is what makes duplicate webhook deliveries
-- a no-op instead of a duplicate lead / duplicate email.
-- ----------------------------------------------------------------------------
CREATE TABLE processed_events (
    event_id      TEXT PRIMARY KEY,
    lead_email    TEXT NOT NULL,
    source        TEXT NOT NULL DEFAULT 'unknown',
    status        TEXT NOT NULL DEFAULT 'processing'
                    CHECK (status IN ('processing', 'completed', 'failed', 'invalid')),
    received_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed_at  TIMESTAMPTZ
);

CREATE INDEX idx_processed_events_email ON processed_events (lead_email);
CREATE INDEX idx_processed_events_status ON processed_events (status);

-- ----------------------------------------------------------------------------
-- leads: one row per intake event (audit trail). HubSpot is the system of
-- record for the *contact*; this table is the system of record for what the
-- automation received and did with it.
-- ----------------------------------------------------------------------------
CREATE TABLE leads (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email           TEXT NOT NULL,
    first_name      TEXT,
    last_name       TEXT,
    company         TEXT NOT NULL,
    title           TEXT,
    phone           TEXT,
    source          TEXT NOT NULL DEFAULT 'unknown',
    hubspot_contact_id TEXT,
    raw_payload     JSONB NOT NULL,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_leads_email ON leads (email);
CREATE INDEX idx_leads_company ON leads (company);
CREATE INDEX idx_leads_created_at ON leads (created_at);

-- ----------------------------------------------------------------------------
-- enrichment_data: raw enrichment payloads, kept for audit / re-processing
-- (e.g. if the ICP config changes, you can re-score leads without re-calling
-- Apollo).
-- ----------------------------------------------------------------------------
CREATE TABLE enrichment_data (
    id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lead_id     UUID NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
    provider    TEXT NOT NULL DEFAULT 'apollo',
    status      TEXT NOT NULL CHECK (status IN ('matched', 'no_match', 'api_error')),
    payload     JSONB,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_enrichment_lead_id ON enrichment_data (lead_id);

-- ----------------------------------------------------------------------------
-- ai_scores: every AI scoring call, with the model used and full reasoning.
-- Keep raw_response_id (Anthropic message id) rather than the full response
-- body here; the full body is logged at the application layer / provider
-- console if you ever need to dispute usage.
-- ----------------------------------------------------------------------------
CREATE TABLE ai_scores (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lead_id           UUID NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
    score             INTEGER NOT NULL CHECK (score BETWEEN 0 AND 100),
    tier              TEXT NOT NULL CHECK (tier IN ('hot', 'warm', 'cold', 'needs_review')),
    reasoning         TEXT,
    buying_signals    JSONB,
    model             TEXT NOT NULL,
    raw_response_id   TEXT,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_ai_scores_lead_id ON ai_scores (lead_id);
CREATE INDEX idx_ai_scores_tier ON ai_scores (tier);

-- ----------------------------------------------------------------------------
-- outreach_emails: every drafted / sent / rejected email, one row per send
-- attempt (including follow-ups if you enable the V2 sequence).
-- ----------------------------------------------------------------------------
CREATE TABLE outreach_emails (
    id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    lead_id           UUID NOT NULL REFERENCES leads(id) ON DELETE CASCADE,
    subject           TEXT,
    body              TEXT,
    step              TEXT NOT NULL DEFAULT 'initial'
                        CHECK (step IN ('initial', 'follow_up_1', 'follow_up_2')),
    status            TEXT NOT NULL DEFAULT 'draft'
                        CHECK (status IN ('draft', 'pending_approval', 'approved',
                                           'rejected', 'sent', 'failed')),
    approved_by       TEXT,
    gmail_message_id  TEXT,
    sent_at           TIMESTAMPTZ,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_outreach_emails_lead_id ON outreach_emails (lead_id);
CREATE INDEX idx_outreach_emails_status ON outreach_emails (status);

-- ----------------------------------------------------------------------------
-- error_log: every workflow failure, written by the Error Handler workflow.
-- ----------------------------------------------------------------------------
CREATE TABLE error_log (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    workflow_name   TEXT NOT NULL,
    node_name       TEXT,
    execution_id    TEXT,
    execution_url   TEXT,
    error_message   TEXT,
    error_stack     TEXT,
    severity        TEXT NOT NULL DEFAULT 'warning' CHECK (severity IN ('warning', 'critical', 'validation')),
    context         JSONB,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_error_log_severity ON error_log (severity);
CREATE INDEX idx_error_log_created_at ON error_log (created_at);

-- ----------------------------------------------------------------------------
-- daily_stats: view backing the daily Slack digest (see IMPLEMENTATION_GUIDE
-- Section 5, Monitoring). No table needed - it's computed on read.
-- ----------------------------------------------------------------------------
CREATE VIEW daily_stats AS
SELECT
    date_trunc('day', l.created_at)               AS day,
    count(*)                                        AS leads_received,
    count(*) FILTER (WHERE s.tier = 'hot')          AS hot_leads,
    count(*) FILTER (WHERE s.tier = 'warm')         AS warm_leads,
    count(*) FILTER (WHERE s.tier = 'cold')         AS cold_leads,
    count(*) FILTER (WHERE s.tier = 'needs_review') AS needs_review,
    count(oe.id) FILTER (WHERE oe.status = 'sent')  AS emails_sent,
    round(avg(s.score), 1)                          AS avg_score
FROM leads l
LEFT JOIN ai_scores s ON s.lead_id = l.id
LEFT JOIN outreach_emails oe ON oe.lead_id = l.id AND oe.step = 'initial'
GROUP BY 1
ORDER BY 1 DESC;

-- ----------------------------------------------------------------------------
-- Retention: keep raw_payload / error_log lean. Run monthly (cron / n8n
-- Schedule Trigger) rather than never:
--   DELETE FROM error_log WHERE created_at < now() - interval '90 days';
-- ----------------------------------------------------------------------------






