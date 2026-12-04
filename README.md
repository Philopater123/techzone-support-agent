# TechZone Support Agent: AI Customer Support on Telegram (n8n + RAG)

An AI customer-support agent for a (fictional) electronics store in Alexandria, Egypt. Customers chat with a Telegram bot in Egyptian Arabic. The bot answers store-policy questions with RAG, looks up live prices, stock and orders in Postgres, hands the customer over to a human when needed, and logs every message for analytics.

Built with **n8n**, **Supabase (Postgres + pgvector)**, **Groq** and **Ollama**.

> 🎥 **Demo video:** _add link_  ·  💼 **LinkedIn post:** _add link_
>
> ## Screenshots

| Customer chat | Staff handoff |
|---|---|
| <img src="docs/screenshots/telegram-chat.png" width="380"> | <img src="docs/screenshots/staff-handoff.png" width="380"> |

| Daily AI report | IDOR test (another customer's order → 0 rows) |
|---|---|
| <img src="docs/screenshots/daily-report.png" width="380"> | <img src="docs/screenshots/idor-test.png" width="380"> |

**Main workflow**

<img src="docs/screenshots/workflow-overview.png" width="800">

---

## Features

- **RAG over store policies**: delivery, payment, warranty, returns, branches, FAQ (Supabase pgvector)
- **Live data tools**: product prices and stock, order status from Postgres
- **Human-in-the-loop**: the bot hands off to a staff Telegram group; staff reply from the group by replying to a message, and `/close` gives control back to the bot
- **Persistent memory** per customer (Postgres Chat Memory)
- **Error handling**: if the AI fails, the customer gets an apology and staff get an alert with the details; a global Error Workflow covers every other failure
- **Logging and analytics**: every message is logged with its outcome, tools used and response time; SQL views compute KPIs
- **Daily AI report**: every morning the staff group receives yesterday's KPIs plus AI-written insights
- **Arabic-first input handling**: Arabic-Indic digits are normalized (`١٥` → `15`) and Arabic search keywords map to English product names

## Architecture

```mermaid
flowchart LR
    C[Customer<br/>Telegram] --> T[Telegram Trigger]
    S[Staff group<br/>Telegram] --> T
    T --> G{From staff group?}
    G -- yes --> SR[Parse staff reply<br/>reply / close]
    SR --> C
    G -- no --> R{Message type}
    R -- command --> W[Welcome]
    R -- voice / photo / other --> U[Unsupported reply]
    R -- text --> P[Prepare message]
    P --> H{Open handoff?}
    H -- yes --> F[Forward to staff] --> S
    H -- no --> A[AI Agent<br/>Groq]
    A --> KB[(knowledge_base<br/>pgvector)]
    A --> SP[(search_products)]
    A --> OS[(get_order_status)]
    A --> HA[request_human_agent<br/>sub-workflow] --> S
    A -- success --> RP[Send reply] --> C
    A -- error --> AP[Apology + staff alert]
    RP --> L[(message logs)]
    L --> D[Daily report<br/>AI insights] --> S
```

## Tech stack

| Layer | Tool |
|---|---|
| Orchestration | n8n (self-hosted) |
| Channel | Telegram Bot API |
| LLM | Groq (`openai/gpt-oss-120b`) |
| Embeddings | Ollama (`embeddinggemma`) |
| Database / vector store | Supabase (Postgres + pgvector) |

## Workflows

| File | What it does |
|---|---|
| `workflows/01_support_agent.json` | Main bot: routing, AI agent with 4 tools, handoff state, staff replies, error output, logging |
| `workflows/02_knowledge_base_ingestion.json` | Form upload → chunk (600 / 100 overlap) → embed → store in pgvector |
| `workflows/03_human_handoff.json` | Sub-workflow used as an agent tool: saves the handoff and notifies staff once |
| `workflows/04_error_handler.json` | Global Error Workflow → alert to the staff group |
| `workflows/05_daily_report.json` | 9 AM schedule → KPIs from Postgres → AI insights → staff group |

### Agent tools

| Tool | Source | Notes |
|---|---|---|
| `knowledge_base` | pgvector similarity search | Top 4 chunks |
| `search_products` | Parameterized SQL | The AI only supplies the search keyword |
| `get_order_status` | Parameterized SQL | Filtered by the customer's Telegram `chat_id` |
| `request_human_agent` | n8n sub-workflow | The AI only writes the problem summary |

## Design decisions

- **RAG for policies, SQL for live data.** Prices, stock and order status change constantly and need exact values, so they live in tables and are fetched with tools. Only stable text (policies, FAQ) goes into the vector store.
- **Separate ingestion workflow.** Uploading documents happens rarely; answering customers happens all the time. Keeping them apart keeps the main workflow simple.
- **Sub-workflow as a tool.** A handoff needs two steps (save state, notify staff), so it is a small sub-workflow the agent calls as one tool.
- **Handoff state in the database.** While a handoff is open, the bot stays silent and forwards the customer's messages to staff. A partial unique index guarantees at most one open handoff per customer, so staff are never notified twice.
- **Metrics computed in SQL.** KPIs are SQL views; the daily report and any dashboard only read them.

## Security

- **SQL injection:** every query is parameterized (`$1`, `$2`). The model's output is never concatenated into SQL. Tested with `' OR 1=1 --` → no rows returned.
- **IDOR / broken access control:** `get_order_status` filters by the Telegram `chat_id`, which comes from Telegram, not from the model. Asking for another customer's order (`TZ-10003`) returns nothing, even if the user tries to talk the bot into it.
- **Prompt injection:** the system prompt tells the agent to ignore requests to change its rules, and the model never controls identity fields or SQL.
- **Row Level Security** is enabled on every table; views use `security_invoker = true` so they respect RLS.
- **Information disclosure:** the bot never reveals exact stock numbers ("available", "limited", "out of stock").
- **Secrets:** no keys are stored in the workflows (n8n keeps credentials separately). For local development the Postgres connection ignores certificate validation; in production, use Supabase's CA certificate instead.

## Challenges and lessons learned

1. **The model generalized a condition.** The policy said free delivery over 5,000 EGP applies inside Alexandria, but the bot promised it for Cairo too. Fixed by rewriting the source document to be explicit and adding a prompt rule: apply conditions exactly as written.
2. **Stale memory.** After fixing the document, the bot kept repeating the old wrong answer from its persistent chat memory. Clearing the memory fixed it; in production, memory should expire or be cleared when policies change.
3. **The agent skipped retrieval.** For repeated questions the agent answered from memory instead of calling the knowledge base (visible in the logs as `tools_used = []`). Added a rule to always call `knowledge_base` for policy questions.
4. **Duplicate ingestion.** Re-uploading the document without deleting the old chunks mixes old and new versions. Chunks carry `source` and `version` metadata so old versions can be deleted before re-ingesting.
5. **n8n details.** "Always Output Data" on an empty Postgres result breaks item pairing, so downstream expressions use `$('Prepare Message').first()` instead of `.item`. In n8n 2.x, changes only go live after **Publish**.

## Results (testing)

From the first day of testing (small sample, test data):

| Metric | Value |
|---|---|
| Automation rate (answered without a human) | 87.5% |
| Average response time | ~5 s |
| Average time for staff to close a handoff | 16 min |

## Setup

1. **Supabase:** run the files in `sql/` in order (`01` → `04`). In `02_products_orders.sql`, replace `YOUR_TELEGRAM_CHAT_ID` with your own chat id to test orders.
2. **Ollama:** `ollama pull embeddinggemma` and keep Ollama running.
3. **Telegram:** create a bot with @BotFather; create a staff group, add the bot as admin, and get the group's chat id.
4. **n8n:** import the five workflows from `workflows/`, then:
   - create credentials: Telegram, Groq, Ollama, Supabase API, Postgres (Supabase session pooler)
   - replace `YOUR_STAFF_GROUP_CHAT_ID` with your staff group's chat id
   - in the main workflow, open `request_human_agent` and select the **TechZone - Human Handoff** workflow
   - set **TechZone - Error Handler** as the Error Workflow (workflow settings) for the other workflows
   - set the workflow timezone to `Africa/Cairo`
5. **Knowledge base:** run the ingestion workflow and upload `knowledge-base/techzone_knowledge_base.md`.
6. **Publish** the support agent, error handler, handoff and daily report workflows.

n8n must be reachable over HTTPS for Telegram webhooks (for local development, a tunnel such as ngrok).

## Project structure

```
├── workflows/        n8n workflow exports (no credentials)
├── sql/              tables, functions, demo data, analytics views
├── knowledge-base/   store policy document used for RAG
└── docs/screenshots/
```

## Future improvements

- Voice-note support (speech-to-text), since many customers in Egypt send voice messages
- Automatic re-ingestion that deletes the previous `version` of a document
- Memory expiry (TTL) for chat history
- An evaluation set (n8n Evaluations) to regression-test answers after each change
- A visual dashboard on top of the analytics views

## Author

**Philopater Ayman Fawzy** · Computer Science & AI student, Pharos University in Alexandria
[LinkedIn](https://www.linkedin.com/in/philopater-ayman-ai/) · [GitHub](https://github.com/Philopater123)

---

_All store data in this project is fictional and used for demonstration only._
