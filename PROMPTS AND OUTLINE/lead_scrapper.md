
Understood. Let's build the compliant, high-volume outbound version you suggested:

I want an n8n workflow that aggregates massive volumes of active AI/ML job opportunities across public feeds, structures the hiring intent signal, and routes them for human review without auto-sending unverified cold emails.

Requirements:

1. Multi-Source Scraping Engine:

   - Scrape public listings from RemoteOK (tag=ai / machine-learning), Hacker News "Who is Hiring" API/feed, and Jobicy.
   - Concurrently fetch raw listings across all sources.
2. Normalization & AI/ML Keyword Filtering:

   - Code node merging all listings into a clean array.
   - Deduplicate by company name and job title.
   - Filter strictly for AI/ML keywords: "Machine Learning", "AI Engineer", "LLM", "Data Scientist", "Computer Vision", "NLP", "MLOps".
   - Extract: company_name, job_title, job_url, tags/tech stack, location, date_posted.
3. Outbound Payload Construction:

   - Explicitly tag as outbound hiring intent:
     {
     "company": "<Company Name></company>",
     "title": "<Job Title></job>",
     "job_url": "<Apply URL></apply>",
     "tech_stack": ["<Tags></tags>"],
     "source": "job_intent_scraper",
     "outbound_signal": "Hiring for <Job Title></job>",
     "status": "pending_manual_review"
     }
   - Do NOT guess email addresses or add fake inbound form messages.
4. Output / Review Gate:

   - Batch and send directly to an n8n webhook or insert directly into a Postgres queue.
   - Trigger a consolidated Slack notification listing top matching roles for manual human review and approval.

STRICT OUTPUT RULES:

- Output ONLY valid, ready-to-import n8n workflow JSON.
- Include a 3-step setup guide. No fluff.
