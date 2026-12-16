<div align="center">

<img src="images/cover.png" alt="An on-call agent in n8n that asks before it acts: a CloudWatch alarm, a Nova Pro investigation, and a human approval before the reboot" width="100%" />

# 🚨 AWS Ops Agent in n8n with Amazon Nova Pro

### A real **CloudWatch alarm** lands in **SQS**. n8n picks it up, **Amazon Nova Pro** investigates with read-only tools, and nothing gets touched until a **human clicks Approve**. Only then does a separate role, limited to one tag, reboot the server.

[![n8n](https://img.shields.io/badge/n8n-1.123-FF6B5B?style=flat-square&logo=n8n&logoColor=white)](https://n8n.io)
[![Model](https://img.shields.io/badge/LLM-Amazon%20Nova%20Pro-FFD6A5?style=flat-square&logo=amazonaws&logoColor=black)](https://aws.amazon.com/bedrock/nova/)
[![CloudWatch](https://img.shields.io/badge/CloudWatch-alarm%20%E2%86%92%20SNS%20%E2%86%92%20SQS-5EEAD4?style=flat-square&logo=amazonaws&logoColor=black)](https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/AlarmThatSendsEmail.html)
[![Human in the loop](https://img.shields.io/badge/Human-approves%20every%20fix-FF6B5B?style=flat-square)](#-production-choices)
[![IAM](https://img.shields.io/badge/IAM-read%20only%20%2B%20one%20tag-5EEAD4?style=flat-square)](#-least-privilege-iam)
[![License: MIT](https://img.shields.io/badge/License-MIT-A9B6D3?style=flat-square)](LICENSE)
[![Playlist](https://img.shields.io/badge/YouTube-n8n%20on%20AWS%20playlist-FF0000?style=flat-square&logo=youtube&logoColor=white)](https://www.youtube.com/playlist?list=PLUQvwk3sgTIg)

[![Stars](https://img.shields.io/github/stars/simplynadaf/n8n-bedrock-ops-agent-on-aws?style=social)](https://github.com/simplynadaf/n8n-bedrock-ops-agent-on-aws/stargazers)
[![Forks](https://img.shields.io/github/forks/simplynadaf/n8n-bedrock-ops-agent-on-aws?style=social)](https://github.com/simplynadaf/n8n-bedrock-ops-agent-on-aws/network/members)

> ### Two workflows, one queue, two IAM identities. In my tests Nova Pro traced 8 of 8 real alarms to the right cause, and the reboot happened only after a person approved it.

<table align="center">
<tr>
<td align="center">✅ <b>8 / 8</b><br/>real alarms traced<br/><sub>right cause, right action</sub></td>
<td align="center">🌐 <b>0</b><br/>public URLs<br/><sub>n8n polls SQS</sub></td>
<td align="center">🏷️ <b>1 tag</b><br/>the only thing it can reboot<br/><sub>demo = ops-agent</sub></td>
<td align="center">⏳ <b>30 min</b><br/>approval window<br/><sub>then it expires, nothing runs</sub></td>
</tr>
</table>

[🤔 What It Does](#-what-it-does) · [📸 See It Live](#-see-it-live) · [🧠 How It Works](#-how-it-works) · [🚀 Getting Started](#-getting-started) · [🏭 Production Choices](#-production-choices) · [🔐 IAM](#-least-privilege-iam) · [🐛 Troubleshooting](#-troubleshooting) · [❓ FAQ](#-faq) · [🎬 Video](#-video-article-and-series)

</div>

---

<img src="images/banners/01-what.png" alt="01 What It Does" width="100%" />

## 🤔 What It Does

It's 2 AM, an alarm fires, and someone has to open CloudWatch, dig through metrics and logs, and decide what to do. This repo gives you an n8n **on-call agent** that does the digging and writes the incident up, then **waits for you** before it changes anything.

| What happens | Who does it |
|---|---|
| CPU on `acme-web-01` goes above 80% for a minute | CloudWatch alarm, then SNS, then the SQS queue |
| The alarm is picked up within a minute | n8n polls SQS (no webhook, no public URL) |
| CPU metrics, app logs and instance details are pulled | Nova Pro, with 3 read-only HTTP tools |
| Root cause, evidence and a proposed action are written | Nova Pro, as structured JSON |
| Secrets and personal data are masked | n8n Guardrails node |
| The incident is saved with a link to an approval form | n8n Data Table |
| You read it and click **Approve reboot** or **Reject** | A human, on the n8n form |
| The server is rebooted, and the row records who approved | A separate IAM role that can only reboot tagged instances |

**Two workflows:**

1. 🚨 **Investigate alarms** (`workflows/01-investigate-alarms.json`): SQS, Nova Pro with tools, guardrails, the incident table, the approval form, and the reboot.
2. 🧯 **Log failures** (`workflows/02-log-failures.json`): if the first one ever fails, the error is written into the same table, so nothing fails silently.

> The web server `acme-web-01` and its "nightly invoice rebuild" job belong to **Acme, a made up company**. The CPU load is real.

---

<img src="images/banners/02-live.png" alt="02 See It Live" width="100%" />

## 📸 See It Live

Every screenshot comes from the recorded take, which started from an **empty n8n** (0 workflows, 0 credentials) and no AWS resources.

| **1️⃣ One script creates the AWS side** | **2️⃣ What the two identities may do** |
|:---:|:---:|
| <img src="images/02-stack.png" alt="create-ops-stack.sh creating the log group, instance, queues, alarm, IAM user and reboot role" width="440"> | <img src="images/03-policy.png" alt="The IAM statements: queue, alarms and metrics, one log group, describe instances, Nova Pro only, assume the reboot role, reboot tagged instances" width="440"> |
| **3️⃣ The investigation workflow** | **4️⃣ A real alarm fires** |
| <img src="images/05-agent-workflow.png" alt="The n8n workflow: poll SQS, parse, dedupe, Nova Pro agent with three tools, guardrail, save incident, wait for a human, reboot" width="440"> | <img src="images/06-alarm.png" alt="watch-alarm.sh showing CPU jump to 93 percent and the alarm switching to ALARM" width="440"> |
| **5️⃣ The run pauses for a human** | **6️⃣ What Nova Pro found** |
| <img src="images/07-execution-waiting.png" alt="n8n execution list with the investigation run in Waiting state" width="440"> | <img src="images/08-agent-output.png" alt="Nova Pro output: severity high, root cause the nightly invoice rebuild, peak CPU 99.99 percent, two log lines with times, proposed action reboot_instance" width="440"> |
| **7️⃣ Incident saved: waiting for approval** | **8️⃣ Root cause and approval link** |
| <img src="images/09-incident-waiting.png" alt="The incidents table: incident 289, status waiting for approval, proposed action reboot_instance, severity high" width="440"> | <img src="images/09b-incident-details.png" alt="The same row scrolled right: the root cause Nova Pro wrote and the approval form link" width="440"> |
| **9️⃣ The approval form** | **🔟 Rebooted, and who approved it** |
| <img src="images/10-approval-form.png" alt="The n8n approval form showing the evidence, a decision dropdown, a name and a note" width="440"> | <img src="images/11-incident-resolved.png" alt="The incident row now says rebooted, approved by Sarvar" width="440"> |
| **1️⃣1️⃣ Proof from the server's own logs** | **1️⃣2️⃣ Teardown** |
| <img src="images/12-logs-after.png" alt="App logs: load average above 2 while the job runs, then started after boot and load near zero" width="440"> | <img src="images/13-teardown.png" alt="teardown-ops-stack.sh deleting the instance, alarm, topic, queues, logs, user and roles" width="440"> |

---

<img src="images/banners/03-arch.png" alt="03 How It Works" width="100%" />

## 🧠 How It Works

```mermaid
flowchart LR
  subgraph AWS["☁️ Your AWS account"]
    EC2[EC2 acme-web-01<br/>tag demo=ops-agent] -- CPU metric --> CW{{CloudWatch alarm<br/>CPU > 80% for 1 min}}
    CW --> SNS[SNS topic] --> Q[(SQS queue<br/>+ dead-letter queue)]
    EC2 -- app logs --> LG[(CloudWatch Logs<br/>/acme/web-01)]
  end
  subgraph N8N["🔁 n8n: Investigate alarms"]
    P[Every minute:<br/>read the queue] --> X[Parse alarm<br/>drop account id] --> D{Seen before?}
    D -- new --> A[Nova Pro agent]
    A <-- read only --> T1[get_cpu_metric]
    A <-- read only --> T2[search_app_logs]
    A <-- read only --> T3[describe_instance]
    A --> G[Guardrail<br/>mask secrets + PII] --> S[(Data table<br/>incidents)]
    S --> W{{Wait for a human<br/>form, 30 min}}
    W -- Approve reboot --> R[Reboot via<br/>assume role]
    W -- Reject or timeout --> N[Do nothing,<br/>record why]
  end
  Q --> P
  T1 -.-> CW
  T2 -.-> LG
  R -- ec2:RebootInstances<br/>only tag demo=ops-agent --> EC2
```

### 🙋 Why a human approves every fix

Nova Pro got the cause right in all 8 of my test alarms. That is a good rate for **reading** evidence, and not a reason to let it **act** alone at 2 AM. Diagnosis is cheap to get wrong, a reboot is not. So the agent only proposes, and the workflow pauses on an n8n form. Approve, and the reboot runs. Reject, or ignore it for 30 minutes, and nothing happens. Either way the row records who decided and when.

### 🛠️ Tech stack

| Part | What | Why |
|---|---|---|
| Orchestration | n8n 1.123 (self hosted, Docker) | Visual, versionable workflows with a built-in wait form |
| LLM | Amazon Nova Pro (`us.amazon.nova-pro-v1:0`) | Strong tool use, runs in your account |
| Alarm path | CloudWatch alarm, SNS, SQS with a dead-letter queue | n8n polls, so it needs no public endpoint |
| Tools | n8n HTTP Request nodes signed with the AWS credential | Any AWS API, scoped by IAM and by allowed domains |
| Incidents | n8n Data Table | No extra database |
| Approval | n8n Wait node, "On form submitted" | Built in, with a time limit |
| Fix | IAM role via "AWS (Assume Role)" with an external ID | The agent's key alone cannot reboot anything |

---

<img src="images/banners/04-start.png" alt="04 Getting Started" width="100%" />

## 🚀 Getting Started

### 📋 Prerequisites

- n8n self hosted with Docker Compose (see [secure-n8n-on-aws](https://github.com/simplynadaf/secure-n8n-on-aws))
- AWS CLI v2 with admin rights for setup, plus `jq`
- Amazon Nova Pro available in your account (us-east-1)

### 1️⃣ Create the AWS side

```bash
git clone https://github.com/simplynadaf/n8n-bedrock-ops-agent-on-aws.git
cd n8n-bedrock-ops-agent-on-aws
./scripts/create-ops-stack.sh
```

In about 40 seconds it creates the log group, a t3.micro `acme-web-01` (no inbound rules, SSM only), the SQS queue with a dead-letter queue, the SNS topic, the alarm, the read-only IAM user `n8n-ops-agent` and the role `n8n-ops-reboot`. Keys, role ARN and external ID go to `/tmp/n8n-ops-demo.env` (chmod 600).

### 2️⃣ Create the incidents table

**Overview > Data tables > Create data table** named `incidents` with text columns:
`incident_id`, `status`, `proposed_action`, `severity`, `alarm`, `instance_id`, `root_cause`, `approval_link`.

### 3️⃣ Import both workflows

1. Import `workflows/02-log-failures.json`, pick `incidents` in **Log the failure**, save.
2. Import `workflows/01-investigate-alarms.json` and save.
3. Open **Find the queue** and create an **AWS (IAM)** credential with the key from `/tmp/n8n-ops-demo.env`. Set **Allowed HTTP Request Domains** to `sqs.us-east-1.amazonaws.com, monitoring.us-east-1.amazonaws.com, logs.us-east-1.amazonaws.com, ec2.us-east-1.amazonaws.com`.
4. Open the other AWS nodes and both Nova Pro nodes once. n8n picks the only matching credential.
5. Open **Reboot acme-web-01** and create an **AWS (Assume Role)** credential: the same key, the role ARN and external ID from the env file, allowed domain `ec2.us-east-1.amazonaws.com`.
6. Pick `incidents` in **Save the incident**, **Mark as rebooted** and **Mark as declined**.
7. **⋯ > Settings > Error Workflow**: choose **OPS 2: Log failures**. Save and switch the workflow **on**.

### 4️⃣ Break something, for real

```bash
./scripts/start-report-job.sh     # starts a CPU hungry "nightly invoice rebuild" through SSM
./scripts/watch-alarm.sh          # CPU and alarm state every 15 s until it fires
```

In my runs the alarm fired 1 to 3 minutes after the job started. Within a minute n8n has an incident in the table, with a link to the approval form.

### 5️⃣ Approve (or reject)

Open the `approval_link` from the table, read the evidence, choose **Approve reboot**, add your name. Check the server came back:

```bash
aws logs tail /acme/web-01 --since 6m --format short
```

### 6️⃣ Tear down

```bash
./scripts/teardown-ops-stack.sh   # instance, alarm, topic, queues, logs, user, roles, key file
```

### 📁 Project structure

```
n8n-bedrock-ops-agent-on-aws/
├── workflows/
│   ├── 01-investigate-alarms.json   # SQS, Nova Pro + 3 tools, guardrail, incidents, approval form, reboot
│   └── 02-log-failures.json         # error workflow: failures land in the same table
├── iam/
│   ├── agent-read-only.template.json
│   └── reboot-role.template.json    # ec2:RebootInstances, only for tag demo=ops-agent
├── scripts/
│   ├── create-ops-stack.sh          # everything on the AWS side, in about 40 s
│   ├── user-data.sh                 # the fake web app, its logs and the report job
│   ├── start-report-job.sh          # break it, through SSM
│   ├── watch-alarm.sh               # CPU and alarm state until it fires
│   └── teardown-ops-stack.sh
├── docs/                            # brand.html + render.py (cover and banners)
└── images/                          # screenshots from the recorded take
```

---

<img src="images/banners/05-prod.png" alt="05 Production Choices" width="100%" />

## 🏭 Production Choices

| Node or setting | Why it is there | Tested |
|---|---|---|
| **SQS polling** every minute | n8n needs no public URL; the queue holds alarms while n8n is down | Picked up within 1 minute in every run |
| **Dead-letter queue** (3 receives) | A message that keeps failing stops looping | By design |
| **Find the queue** by name | No account ID inside the workflow file | Live |
| **Parse the alarm** drops `AWSAccountId` | The raw SNS message carries your account ID | Live |
| **Only new alarms** (`alarm:changed_at`) | The same alarm is never investigated twice | Live |
| **3 read-only tools**, each used once | The agent cannot change anything, and stays fast | 8 / 8 |
| **Structured output + auto fix** | `severity`, `root_cause`, `evidence`, `proposed_action` every time | Valid JSON in every run |
| **Guardrail**: secret keys + selected PII | Nothing secret reaches the table or the form | Selected entities, so log times are kept |
| **Wait for a human**, 30 minute limit | Nothing runs without a decision; a timeout is recorded as expired | Approve and reject live; timeout tested with a 1 minute limit: "expired, nobody answered" |
| **Reboot only if** approved **and** proposed | A typo or a different proposal never reboots | IF node, both conditions |
| **Assume Role** with external ID for the reboot | The agent's own key cannot reboot | Separate credential |
| **Allowed HTTP Request Domains** | Credentials only work against the AWS hosts they need | Set on both credentials |
| **Error workflow** | Failures become rows, not silence | Logged a real failure during the build |

---

<img src="images/banners/06-iam.png" alt="06 Least Privilege IAM" width="100%" />

## 🔐 Least Privilege IAM

**The agent's key** ([`iam/agent-read-only.template.json`](iam/agent-read-only.template.json)):

| Statement | Actions | Scope |
|---|---|---|
| `ReadTheIncidentQueue` | `sqs:GetQueueUrl`, `ReceiveMessage`, `DeleteMessage`, `GetQueueAttributes` | the `n8n-ops-alarms` queue |
| `LookAtAlarmsAndMetrics` | `cloudwatch:DescribeAlarms`, `GetMetricData` | read only |
| `SearchOnlyTheAppLogs` | `logs:FilterLogEvents` | the `/acme/web-01` log group |
| `DescribeInstances` | `ec2:DescribeInstances` | read only |
| `NovaProOnly` | `bedrock:InvokeModel`, `InvokeModelWithResponseStream` | Nova Pro profile + its 3 regions |
| `ModelDropdownsInN8n` | `bedrock:ListFoundationModels`, `ListInferenceProfiles`, `GetInferenceProfile` | needed for n8n's model dropdowns |
| `MayAskForTheRebootRoleOnly` | `sts:AssumeRole` | the `n8n-ops-reboot` role |

**The reboot role** ([`iam/reboot-role.template.json`](iam/reboot-role.template.json)): `ec2:RebootInstances`, only when `aws:ResourceTag/demo = ops-agent`, and only for a caller that presents the external ID.

> ⚠️ In n8n 1.123 the **AWS Bedrock Chat Model node accepts only the "AWS (IAM)" credential**, so the agent uses one scoped access key. The HTTP Request node does accept "AWS (Assume Role)", which is how the reboot gets its own identity.

---

<img src="images/banners/07-debug.png" alt="07 Troubleshooting" width="100%" />

## 🐛 Troubleshooting

Every one of these happened to me while building this.

| Symptom | Cause | Fix |
|---|---|---|
| SQS reply stays one long string | AWS answers `application/x-amz-json-1.0`, which n8n does not parse as JSON | Turn on **Full Response** and parse the body in a Code node |
| `Converting circular structure to JSON ... IncomingMessage` | Response Format set to JSON or Text on a signed AWS call | Leave it on auto with **Full Response** on |
| SQS `400 SerializationException` | The queue URL was read from `body`, but n8n put the reply in `data` | Read `$json.body ?? $json.data` |
| Data table list says `Could not load list` | The workflow was imported but not saved yet | Save first, then pick the table |
| Log times masked as `<DATE_TIME>` | Guardrail PII set to "all" | Select only the entities you need |
| `QueueDeletedRecently` when you run the script again | SQS blocks the same name for 60 s after a delete | Wait a minute after teardown |
| `MalformedPolicyDocument: Invalid principal` | The brand new IAM user is not visible to IAM yet | The script retries for up to a minute |
| Form resume fails right after the pause | A scripted URL-encoded POST within a second of the pause | Submit like a browser (multipart); people never hit this |
| Workflow will not delete over the REST API | n8n wants it archived first | `POST /rest/workflows/{id}/archive`, then delete |

---

<img src="images/banners/08-faq.png" alt="08 FAQ" width="100%" />

## ❓ FAQ

<details><summary><b>Why SQS and not a webhook from SNS?</b></summary>

A webhook needs n8n on a public URL. With SQS, n8n reaches out to AWS, alarms wait in the queue if n8n is down, and a failing message ends up in the dead-letter queue instead of being lost.
</details>

<details><summary><b>Why not let the agent reboot on its own?</b></summary>

It was right 8 of 8 times in my tests, and that is still a small sample. The first time it is wrong at 2 AM costs more than a click. Start with approval, keep the table as an audit trail, and only automate an action after you have seen it be right many times.
</details>

<details><summary><b>Can I use Slack or email for the approval?</b></summary>

Yes. The Wait node can resume on a webhook too, so a Slack button or an email link can approve. The form keeps this repo free of extra apps.
</details>

<details><summary><b>Does it work for other alarms?</b></summary>

The parse step reads any CloudWatch alarm from SNS. Point more alarms at the same topic and give the agent tools for what those alarms need, for example RDS metrics or ALB logs. Keep each tool read only.
</details>

<details><summary><b>What does it cost?</b></summary>

Nova Pro on demand in us-east-1 is $0.0008 per 1K input tokens and $0.0032 per 1K output tokens (AWS Price List API). The t3.micro test server is about $0.0104 per hour while it runs. SQS, SNS and one alarm stay in the free tier at this volume. Run the teardown when you are done.
</details>

<details><summary><b>Why does the reboot role need a tag condition?</b></summary>

Even with an approved form, the role can only reboot instances tagged `demo = ops-agent`. If the agent ever proposes the wrong instance, AWS refuses.
</details>

---

<img src="images/banners/09-series.png" alt="09 Video, Article and Series" width="100%" />

## 🎬 Video, Article and Series

▶️ **Full series playlist:** [n8n on AWS: Zero to AI Agent](https://www.youtube.com/playlist?list=PLUQvwk3sgTIg)

📺 **Video walkthrough:** _coming soon_ · 📝 **Dev.to article:** _coming soon_

| Build | Repo |
|---|---|
| 🔒 Secure self hosted n8n on AWS | [secure-n8n-on-aws](https://github.com/simplynadaf/secure-n8n-on-aws) |
| 🧱 Self host n8n on EC2 | [self-host-n8n-on-ec2](https://github.com/simplynadaf/self-host-n8n-on-ec2) |
| 🤖 n8n AI agent on Amazon Bedrock with Nova Pro | [n8n-bedrock-chat-agent-on-aws](https://github.com/simplynadaf/n8n-bedrock-chat-agent-on-aws) |
| 📚 Production RAG agent with Nova Pro | [n8n-bedrock-rag-agent-on-aws](https://github.com/simplynadaf/n8n-bedrock-rag-agent-on-aws) |
| **🚨 AWS ops agent: investigates real alarms, reboots only after you approve (this repo)** | **you are here** |

---

## 🤝 Contributing

Ideas that would help:

- 🔌 More read-only tools: RDS metrics, ALB access logs, recent deployments
- 💬 A Slack approval path next to the form
- 🧪 A GitHub Action that replays saved alarm messages against a test n8n

Fork, create a branch, commit, and open a pull request.

## 📝 License

MIT. See [LICENSE](LICENSE).

## ⭐ Star History

[![Star History Chart](https://api.star-history.com/svg?repos=simplynadaf/n8n-bedrock-ops-agent-on-aws&type=Date)](https://star-history.com/#simplynadaf/n8n-bedrock-ops-agent-on-aws&Date)

---

<div align="center">

### 👨‍💻 Sarvar Nadaf

Cloud Architect · AI Infrastructure & DevOps

[![Website](https://img.shields.io/badge/Web-sarvarnadaf.com-FF6B5B?style=flat-square&logo=googlechrome&logoColor=white)](https://sarvarnadaf.com)
[![YouTube](https://img.shields.io/badge/YouTube-@sarvar--nadaf-FF0000?style=flat-square&logo=youtube&logoColor=white)](https://www.youtube.com/@sarvar-nadaf)
[![Dev.to](https://img.shields.io/badge/Dev.to-@sarvar__04-0A0A0A?style=flat-square&logo=devdotto&logoColor=white)](https://dev.to/sarvar_04)
[![LinkedIn](https://img.shields.io/badge/LinkedIn-sarvar04-0A66C2?style=flat-square&logo=linkedin&logoColor=white)](https://www.linkedin.com/in/sarvar04/)
[![X](https://img.shields.io/badge/X-@SarvarN__04-000000?style=flat-square&logo=x&logoColor=white)](https://x.com/SarvarN_04)
[![AWS Builder](https://img.shields.io/badge/AWS%20Builder-@sarvar-5EEAD4?style=flat-square&logo=amazonaws&logoColor=black)](https://builder.aws.com/community/@sarvar)

⭐ If this saves you a 2 AM page, star the repo.

</div>
