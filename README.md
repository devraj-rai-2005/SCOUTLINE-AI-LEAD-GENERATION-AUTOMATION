# 🚀 ScoutLine AI
### Autonomous Job Intelligence & Outreach Engine

**ScoutLine AI** is an enterprise-grade, event-driven job intelligence and outreach automation platform built with **n8n, Google Gemini, PostgreSQL, and Gmail API**.

The system continuously discovers relevant AI/ML engineering opportunities across multiple job sources, filters and deduplicates listings, qualifies opportunities, generates context-aware application emails using an LLM, attaches the candidate's resume, and creates **ready-to-review Gmail drafts**.

> **Discover → Filter → Qualify → Personalize → Stage → Human Approval**

The system is intentionally designed with a **Human-in-the-Loop** architecture: it prepares applications automatically but never sends them without human approval.

---

## 🧠 What Problem Does It Solve?

Searching and applying for technical jobs manually involves repetitive work:

- Finding relevant opportunities
- Filtering irrelevant listings
- Checking whether a company is worth applying to
- Finding recruiter/contact information
- Writing personalized emails
- Attaching the correct resume
- Tracking previously processed opportunities
- Avoiding duplicate outreach

ScoutLine AI automates this entire pipeline while keeping the final decision with the human.

---

# 🏗️ System Architecture

```text
                         ┌──────────────────────┐
                         │   JOB SOURCES        │
                         │                      │
                         │ Hacker News          │
                         │ RemoteOK             │
                         │ Jobicy               │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │  INGESTION ENGINE    │
                         │                      │
                         │ Parse                │
                         │ Normalize            │
                         │ Sanitize             │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │ INTELLIGENT FILTER   │
                         │                      │
                         │ AI/ML                │
                         │ NLP                  │
                         │ Python               │
                         │ Agentic AI           │
                         │ Relevance Rules      │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │   IDEMPOTENCY LAYER  │
                         │                      │
                         │ Event Hashing        │
                         │ Deduplication        │
                         │ PostgreSQL            │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │   LEAD QUALIFICATION │
                         │                      │
                         │ Email Validation     │
                         │ Contact Enrichment    │
                         │ Opportunity Scoring   │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │   GEMINI AI ENGINE   │
                         │                      │
                         │ Job Context          │
                         │ Candidate Profile    │
                         │ Personalized Pitch   │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │  OUTREACH STAGING    │
                         │                      │
                         │ Resume Attachment    │
                         │ Gmail Draft Creation │
                         └──────────┬───────────┘
                                    │
                                    ▼
                         ┌──────────────────────┐
                         │   HUMAN REVIEW       │
                         │                      │
                         │ Verify → Edit → Send │
                         └──────────────────────┘
```

---

# ⚡ Core Capabilities

## 1. Multi-Source Job Intelligence

ScoutLine AI aggregates opportunities from multiple technical job sources, including:

- Hacker News — Who is Hiring
- RemoteOK
- Jobicy
- Additional sources can be added through the ingestion layer

Listings are normalized into a common internal structure before processing.

---

## 2. Intelligent Job Filtering

The system identifies opportunities relevant to technical profiles such as:

- Artificial Intelligence
- Machine Learning
- NLP
- LLM Engineering
- Generative AI
- Agentic AI
- Python Engineering
- AI Automation
- Backend / AI Infrastructure

It also removes irrelevant, malformed, joke, duplicate, or low-quality listings.

---

## 3. Deterministic Idempotency

Every opportunity is converted into a deterministic event signature.

```text
Company + Job Title + Source
            │
            ▼
       Event Hash
            │
            ▼
      PostgreSQL
            │
     ┌──────┴──────┐
     │             │
   Exists        New
     │             │
   Skip         Process
```

This prevents the same opportunity from triggering repeated outreach.

---

## 4. Lead Validation & Enrichment

Where contact information is available, the system can integrate with:

- ZeroBounce
- Apollo
- Other enrichment providers

This allows the pipeline to validate and enrich recruiter or hiring-contact information before generating outreach.

---

# 🤖 AI-Powered Outreach Generation

Google Gemini analyzes the opportunity and generates a contextual application message.

The generation process considers:

```text
Job Description
      +
Company Context
      +
Candidate Profile
      +
Relevant Skills
      +
Resume
      │
      ▼
Personalized Outreach
```

The goal is to avoid generic:

> "I am writing to express my interest..."

style applications.

Instead, the system generates concise outreach based on the actual role, requirements, and candidate capabilities.

---

# 📎 Automated Resume Attachment

ScoutLine AI loads the candidate's resume as binary data inside the n8n execution environment.

The generated email draft is then created with:

- Recipient
- Subject
- Personalized message
- Resume attachment
- Relevant job context

---

# 🛡️ Human-in-the-Loop Safety

ScoutLine AI **does not automatically send applications**.

Instead:

```text
AI Generates Draft
       ↓
Gmail Draft
       ↓
Human Reviews
       ↓
Human Edits
       ↓
Human Sends
```

This prevents accidental outreach and gives the user complete control over the final communication.

---

# 🗄️ Persistence & Auditability

PostgreSQL acts as the persistence layer for the automation pipeline.

The database can track:

| Data | Purpose |
|---|---|
| Event ID | Unique opportunity identification |
| Company | Organization information |
| Job Title | Opportunity identification |
| Source | Job origin |
| Processing Status | Pipeline state |
| Contact | Recruiter / hiring contact |
| Timestamp | Processing history |
| Error Data | Failure auditing |

This makes the workflow significantly more reliable than a simple stateless scraper.

---

# 🧩 Technology Stack

| Layer | Technology |
|---|---|
| Workflow Orchestration | n8n |
| LLM | Google Gemini |
| Database | PostgreSQL |
| Email | Gmail API |
| Validation | ZeroBounce |
| Enrichment | Apollo |
| Communication | Slack Webhooks |
| Data Sources | Hacker News, RemoteOK, Jobicy |
| Runtime | Self-hosted n8n |

---

# 🔄 Event-Driven Workflow

ScoutLine AI is divided into independent workflows rather than one large monolithic automation.

### Workflow 1 — Job Intelligence

```text
Scheduler
   ↓
Job Sources
   ↓
Parser
   ↓
Sanitization
   ↓
Filtering
   ↓
Deduplication
   ↓
Lead Intake Webhook
```

### Workflow 2 — Qualification & Outreach

```text
Lead Intake Webhook
        ↓
Qualification
        ↓
PostgreSQL
        ↓
Contact Validation
        ↓
AI Personalization
        ↓
Resume Attachment
        ↓
Gmail Draft
        ↓
Human Review
```

This separation makes the system easier to maintain, debug, scale, and extend.

---

# ⚙️ Local Setup

## Prerequisites

Install/configure:

- n8n
- PostgreSQL
- Google Gemini API
- Gmail OAuth2
- ZeroBounce API *(optional)*
- Apollo API *(optional)*

Install n8n:

```bash
npm install n8n -g
```

---

## Environment Configuration

Example configuration:

```env
N8N_DEFAULT_BINARY_DATA_MODE=filesystem
N8N_ENFORCE_SETTINGS_FILE_PERMISSIONS=false
```

Configure your API credentials securely through n8n's credential system rather than hardcoding secrets inside workflows.

---

# 📄 Resume Configuration

Place the resume inside the configured n8n binary/file storage environment.

Example Windows path:

```text
C:\Users\<YOUR_USER>\.n8n-files\DEVRAJ_RESUME.pdf
```

The exact path can be changed depending on your deployment architecture.

---

# 🚀 Running the System

Once the workflows and credentials are configured:

```text
Start n8n
    ↓
Run Job Intelligence Workflow
    ↓
Relevant opportunities discovered
    ↓
Lead Intake Webhook
    ↓
Qualification Pipeline
    ↓
AI-generated outreach
    ↓
Gmail Draft
    ↓
Human Review
```

The final applications appear inside the Gmail Drafts folder for review.

---

# 📊 Example Processing Flow

```text
RemoteOK
   │
   ├── Job Found
   │
   ▼
Is it AI/ML Relevant?
   │
   ├── No → Discard
   │
   └── Yes
        │
        ▼
Already Processed?
        │
        ├── Yes → Skip
        │
        └── No
             │
             ▼
        Qualify Lead
             │
             ▼
       Find Contact
             │
             ▼
      Gemini Personalization
             │
             ▼
       Attach Resume
             │
             ▼
        Gmail Draft
             │
             ▼
        Human Review
```

---

# 💼 Commercial Potential

Although ScoutLine AI is designed as a job intelligence and outreach platform, the underlying architecture can be generalized into a broader **AI-powered lead automation platform**.

The same architecture can support:

### Recruitment Automation

```text
Candidate / Job Sources
        ↓
Qualification
        ↓
Enrichment
        ↓
Personalized Outreach
        ↓
Recruiter Review
```

### B2B Sales Automation

```text
Inbound Lead
     ↓
Validation
     ↓
Company Enrichment
     ↓
ICP Qualification
     ↓
AI Personalization
     ↓
Sales Draft
     ↓
Human Approval
```

This makes ScoutLine AI more than a job scraper—it demonstrates a reusable **event-driven AI automation architecture**.

---

# 🧠 Engineering Concepts Demonstrated

ScoutLine AI demonstrates practical experience with:

- Event-driven architecture
- Workflow orchestration
- Webhook-based communication
- API integration
- LLM-powered generation
- Prompt engineering
- Data normalization
- Deterministic idempotency
- PostgreSQL persistence
- Error auditing
- Binary file processing
- OAuth2 integrations
- Human-in-the-loop systems
- Multi-source data ingestion
- Lead enrichment
- Automated email generation
- Production-oriented workflow design

---

# 🔐 Security Considerations

Sensitive credentials should never be committed to GitHub.

Use:

- n8n credential management
- Environment variables
- OAuth2
- Secret management
- `.gitignore`

Example:

```gitignore
.env
*.pdf
credentials/
secrets/
```

---

# 📈 Future Improvements

Potential extensions include:

- Job relevance scoring using embeddings
- Semantic job matching
- Recruiter LinkedIn enrichment
- Company intelligence agents
- Application tracking dashboard
- Follow-up automation
- Response classification
- Gmail reply monitoring
- Application analytics
- LLM-based opportunity ranking
- Multi-resume selection
- Autonomous application prioritization

---

# 🎯 Project Philosophy

ScoutLine AI follows a simple principle:

> **Automate the repetitive work. Keep important decisions human-controlled.**

The system handles discovery, filtering, qualification, personalization, and preparation.

The human handles the final decision.

---

# 👨‍💻 Built For

**DEV — AI Engineer**

Focused on building production-grade systems around:

**AI Agents • LLMs • Agentic AI • Automation • RAG • Machine Learning • AI Engineering**

---

# ⭐ Why ScoutLine AI?

ScoutLine AI demonstrates how modern AI systems can move beyond simple chatbots and become **reliable workflow-driven systems that interact with real-world data, APIs, databases, files, and communication platforms.**

It combines:

**Data → Automation → AI → Persistence → Human Control**

into one production-oriented pipeline.