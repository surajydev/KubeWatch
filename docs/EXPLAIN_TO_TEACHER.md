# How to Explain KubeWatch to the Teacher
### (Read this file. Then explain each part in your own words.)

**How this file works**
- Each part has: 🧠 **Understand** (simple explanation, often with an everyday example) → 🗣️ **Say** (what you can say to the teacher) → 📌 **Syllabus** (which unit/topic this is).
- Read it top to bottom once. It follows the order you would present: the idea → the use case → each tool → the syllabus topics → the demo → hard questions.
- Words in **bold** are the important keywords. Try to use them when you speak.

---

## PART 1 – THE BIG IDEA

### 1.1 What is KubeWatch? (your opening, 30 seconds)

🧠 **Understand**
Imagine a shop that is open 24 hours. You need:
- someone to **watch** the shop all the time (monitoring),
- an **alarm** that rings when something goes wrong (alerting),
- a **manager** who replaces a sick worker immediately and hires extra workers when it gets busy (Kubernetes automation).

KubeWatch does exactly this for a software application.

🗣️ **Say**
> "My project is KubeWatch, a Kubernetes monitoring and alerting platform. I built a small Spring Boot application, put it in a Docker container and deployed it on Kubernetes. Then I installed a monitoring system – Prometheus, Grafana and Alertmanager – using Helm. Prometheus collects the application's health and performance data, Grafana shows it as dashboards, and Alertmanager sends alerts when something goes wrong. Kubernetes automatically restarts failed containers, replaces deleted pods, adds pods when load increases and updates the app without downtime. I tested everything live on my laptop and then deployed it on AWS so anyone can open it in a browser."

### 1.2 Why did I make this? (the problem)

🧠 **Understand**
Real companies run their apps as many small copies (containers). These copies start, stop and move all the time. Problems:
1. A copy can crash or become slow and **nobody notices**.
2. People find problems **only when customers complain**.
3. Fixing things **by hand** (restarting, adding servers, releasing updates) is slow and causes downtime.

🗣️ **Say**
> "In real companies, applications run as many containers. Without monitoring, a failure can go unnoticed until users complain, and fixing things manually is slow. My project solves this with automatic monitoring, automatic alerts and Kubernetes automation."

### 1.3 Use cases (where this is useful in real life)

🗣️ **Say** (pick 2–3)
> - "**Online shopping sale:** traffic suddenly increases. The autoscaler adds more pods automatically and removes them later."
> - "**Night-time crash:** a pod crashes at 2 AM. Kubernetes restarts it automatically and the alert tells the engineer what happened."
> - "**Releasing a new version:** the company releases version 1.0.1 without stopping the website – that's a rolling update – and can go back instantly with a rollback."
> - "**Finding problems early:** if the error rate goes above 10 %, the team gets an alert before customers complain."
> - "**Capacity planning:** the dashboards show how much CPU and memory the app really uses, so the team knows how many servers to buy."

---

## PART 2 – HOW IT WORKS (THE ARCHITECTURE)

### 2.1 The picture (draw this on the board)

```
   User's browser
        │
        ▼
   Service (load balancer inside Kubernetes)
     ├──► Pod 1 (my app)  ──┐
     └──► Pod 2 (my app)  ──┤  each pod shows its numbers at /actuator/prometheus
                            ▼
                      Prometheus  ◄── also collects node + Kubernetes data
                      │       │
                      ▼       ▼
                  Grafana   Alertmanager ──► sends alert back to my app
                (dashboards)  (alarm system)

   HPA (autoscaler) watches CPU and adds/removes pods
```

### 2.2 Follow the data (explain the picture in 4 steps)

🗣️ **Say**
> "1. My application runs as 2 pods. Each pod publishes its numbers – requests, errors, response time, memory – at a web page called `/actuator/prometheus`.
> 2. Every 15 seconds, **Prometheus** visits that page on every pod and stores the numbers. It finds the pods automatically using a **ServiceMonitor**.
> 3. **Grafana** reads from Prometheus and shows graphs. My own web dashboard also reads from Prometheus.
> 4. Prometheus checks my **10 alert rules** every 15 seconds. When a rule is true for long enough, it sends the alert to **Alertmanager**, which delivers it to my application's webhook.
> At the same time, the **HPA** watches CPU usage and adds pods when the app is busy."

---

## PART 3 – EVERY TOOL: WHAT IT IS, WHAT I DID, WHY

### 3.1 The application – Spring Boot (Java 21)

🧠 **Understand**
The application is small on purpose. It is the "patient" that we monitor. It has pages that:
- work normally (`/api/metrics-demo` – takes 10–100 ms),
- always fail (`/api/error-demo` – returns error 500),
- show health (`/actuator/health`) and metrics (`/actuator/prometheus`),
- let me cause problems on purpose for the demo (CPU load, break the health check).

Two libraries do the monitoring work inside the app:
- **Spring Boot Actuator** – adds health and metrics pages automatically.
- **Micrometer** – counts and measures things (requests, errors, time, memory) and writes them in Prometheus format.

🗣️ **Say**
> "The application is a Spring Boot REST API. I kept it simple because the subject is automation and monitoring. Spring Boot Actuator gives health endpoints that Kubernetes uses, and Micrometer exports metrics in Prometheus format. I also created my own metrics, like `kubewatch_requests_total` and `kubewatch_errors_total`."

❓ **Why Spring Boot?** "It has monitoring and Kubernetes health checks built in, so I needed almost no extra code."

---

### 3.2 Docker – containerization

🧠 **Understand**
A **container** is like a **lunchbox**: the app plus everything it needs, packed together. It works the same on any computer. Unlike a virtual machine, it doesn't carry a whole operating system, so it is small and starts in seconds.
- **Image** = the recipe/template (read-only).
- **Container** = a running copy made from the image.

**My Dockerfile uses a multi-stage build:**
- Stage 1 (big kitchen): has the JDK and Maven, builds the app into a JAR file.
- Stage 2 (small lunchbox): only the Java runtime + the JAR. The big tools are thrown away.

Other good things in my Dockerfile:
- Runs as a **non-root user** (safer).
- `JAVA_TOOL_OPTIONS=-XX:MaxRAMPercentage=60` → Java uses 60 % of the container's memory limit, not the whole laptop's memory.
- The **version** (1.0.0 / 1.0.1) is put in at build time.

🗣️ **Say**
> "I containerized the app with a multi-stage Dockerfile. The first stage builds the JAR with the JDK and Maven, and the final image contains only the Java runtime and the JAR, so it is smaller and more secure. It runs as a non-root user, and the Java heap is sized from the container's memory limit."

📌 **Syllabus:** Unit I – Containerization concepts, Docker.

---

### 3.3 Kubernetes – the manager

🧠 **Understand**
Kubernetes is like a **manager** of workers (containers). You don't tell it *how* to do things. You write what you *want* in a YAML file – for example "I want 2 copies of my app" – and Kubernetes keeps checking and fixing until reality matches. This checking is called the **reconciliation loop**. It is the reason for self-healing.

**Parts of Kubernetes (architecture)** – explain using my demos:
| Part | Simple meaning | Where it appears in my project |
|------|---------------|--------------------------------|
| **API server** | The front desk – every request goes through it | Every `kubectl` command |
| **etcd** | The notebook where everything is written down | Stores my Deployment, Service, HPA… |
| **Scheduler** | Decides which machine a new pod goes to | Places new pods (self-healing, autoscaling) |
| **Controller manager** | Supervisors who keep "wanted = actual" | Recreates a deleted pod; runs the HPA |
| **kubelet** | Worker on each machine; starts containers and checks health | Restarts my container when the health check fails |
| **kube-proxy** | Traffic police for Services | Spreads requests across my pods |

🗣️ **Say**
> "Kubernetes works on desired state. I declare in YAML that I want 2 replicas, and controllers keep the actual state equal to it. For example, when I delete a pod, the ReplicaSet controller sees only one, creates a new one, the scheduler places it, and the kubelet starts it."

📌 **Syllabus:** Unit I – Kubernetes overview, architecture (control plane and node components).

---

### 3.4 Minikube – my Kubernetes cluster

🧠 **Understand**
Real Kubernetes usually needs many machines. **Minikube** creates a complete Kubernetes cluster on **one** computer (inside Docker). One node does both jobs – control plane (brain) and worker.

Other ways to get Kubernetes (from the syllabus):
- **kubeadm** – you build a real cluster yourself on several machines (master + workers).
- **Amazon EKS** – AWS runs Kubernetes for you (paid).

🗣️ **Say**
> "I used Minikube because it gives the full Kubernetes API on one machine for free. kubeadm needs multiple machines and EKS costs money. My YAML files and Helm charts would work the same on kubeadm or EKS – only the way the cluster is created is different."

📌 **Syllabus:** Unit I – Minikube, kubeadm, EKS, comparison.

---

### 3.5 Kubernetes objects I created

**Namespace** – a separate room. I have two rooms: `kubewatch` (my app) and `monitoring` (Prometheus, Grafana, Alertmanager). Keeps things organised.

**Pod** – the smallest unit; it holds my container. Pods are temporary: when replaced, they get a new name and IP address.

**ReplicaSet** – makes sure the right number of pods is running. Created automatically by the Deployment. One ReplicaSet per version → this is how rollback works.

**Deployment** – manages ReplicaSets and does updates. My settings:
- `replicas: 2` → 2 copies (if one fails, the other still works).
- **Rolling update** `maxSurge: 1, maxUnavailable: 0` → start 1 new pod first, remove an old pod only after the new one is ready → **zero downtime**.
- **Requests** 250m CPU / 384Mi memory (guaranteed), **limits** 500m / 512Mi (maximum).

**ConfigMap** – settings kept outside the image (like a settings sheet): Prometheus address, Service address, whether demo buttons are on. The app reads them as environment variables.

**Labels and selectors** – name tags. All my objects have the tag `app: kubewatch-app`. The Deployment, the Service and the ServiceMonitor all **find the pods using this tag**.

**Annotations** – notes. I use one to record why a rollout happened (`change-cause`), shown in `kubectl rollout history`.

🗣️ **Say**
> "In the kubewatch namespace I have a Deployment with 2 replicas, which creates a ReplicaSet and the pods. Configuration comes from a ConfigMap. The label `app: kubewatch-app` connects the Deployment, the Service and the ServiceMonitor."

📌 **Syllabus:** Unit I – Pods, ReplicaSets, Deployments, Namespaces; Unit II – YAML manifests, labels/selectors/annotations, ConfigMaps.

---

### 3.6 Health checks (probes) – very important

🧠 **Understand** – three kinds of health check:
| Probe | Simple question | If it fails |
|-------|----------------|-------------|
| **Startup** | "Have you finished starting?" | Wait – don't check the others yet (Java needs time to start) |
| **Readiness** | "Are you ready to serve customers?" | Stop sending traffic to this pod (it is **not** restarted) |
| **Liveness** | "Are you alive, or stuck?" | **Restart** the container |

🗣️ **Say**
> "I use three probes on Spring Boot's health endpoints. The startup probe gives Java up to about two minutes to start. If readiness fails, the pod is removed from the Service so it gets no traffic. If liveness fails three times, the kubelet restarts the container. In my demo, I break the liveness check and you can see the restart count go up."

❓ **Hard question:** *"What is the difference between restarting a container and creating a new pod?"*
> "Liveness failure restarts the container inside the same pod – same name, restart count +1. Deleting a pod makes the ReplicaSet create a new pod with a new name."

📌 **Syllabus:** Unit II – Deploying applications; Unit III – production best practices.

---

### 3.7 Service – the load balancer inside Kubernetes

🧠 **Understand**
Pods keep changing their IP address. A **Service** is like a **reception desk with a fixed phone number**: callers always use the same number, and the desk forwards the call to any free worker.
- My Service type is **ClusterIP** → only reachable inside the cluster.
- Other types: **NodePort** (opens a port on the machine), **LoadBalancer** (cloud load balancer with a public IP).
- To open it from my browser I use **`kubectl port-forward`** (a tunnel from my laptop into the cluster).

🗣️ **Say**
> "Pods change their IPs, so I use a ClusterIP Service. It gives a fixed name and spreads traffic across the ready pods using kube-proxy. In my demo I sent 100 requests through the Service and they were split 47 and 53 between the two pods."

❓ **Why ClusterIP and not LoadBalancer?** "A LoadBalancer needs a cloud load balancer, which costs money. Locally I use port-forward; on AWS the server publishes the port."

📌 **Syllabus:** Unit III – Services (ClusterIP, NodePort, LoadBalancer).

---

### 3.8 Autoscaling – HPA

🧠 **Understand**
The **Horizontal Pod Autoscaler** is like a shop manager who **calls extra staff when the queue is long** and sends them home when it is quiet.
- It measures CPU (from **metrics-server**).
- Target: **70 % of the CPU request**.
- Minimum **2** pods, maximum **5**.
- It waits **60 seconds** before adding pods (so short spikes don't cause scaling).
- Formula: `new pods = current pods × current CPU % ÷ target %` (rounded up).

**Why only 2 pods normally?** 2 is the minimum for safety (one can fail). Extra pods are added only when needed – that saves resources.

**Why CPU and not memory?** Java keeps its memory after the load ends, so memory never goes down – a memory rule would add pods and never remove them.

🗣️ **Say**
> "The HPA keeps between 2 and 5 pods and targets 70 % CPU. When I start CPU load, CPU goes to about 101 %, so it calculates 2 × 101 ÷ 70, which rounds up to 3, and adds a pod after about two minutes. When the load stops, it scales back to 2."

📌 **Syllabus:** Unit III – Horizontal Pod Autoscaling, resource requests and limits.

---

### 3.9 Requests and limits

🧠 **Understand**
- **Request** = the amount **reserved** for the pod (like a reserved seat). The scheduler uses it to decide where the pod fits. The HPA percentage is based on it.
- **Limit** = the **maximum**. Too much CPU → slowed down. Too much memory → container killed (OOMKilled) and restarted.

Mine: request 250m CPU (a quarter of a core) and 384Mi; limit 500m and 512Mi.

🗣️ **Say**
> "Requests are guaranteed resources used for scheduling and autoscaling; limits are the maximum. On my AWS server, which has only 2 CPUs, there is room for exactly one extra pod – a fourth pod would stay Pending because all CPU is already reserved."

📌 **Syllabus:** Unit III – Resource requests and limits.

---

### 3.10 Helm – installing everything with one command

🧠 **Understand**
Helm is like an **app store / installer for Kubernetes**.
- **Chart** = the install package (templates + default settings).
- **values.yaml** = my settings for that package.
- **Release** = one installed copy, with **revisions** (versions) – you can **upgrade** or **roll back**.

The monitoring stack has more than 30 Kubernetes objects. Writing them by hand would take thousands of lines. With Helm it is **one command**:
`helm upgrade --install monitoring kube-prometheus-stack --version 93.11.0 -f monitoring/values.yaml`

It installs: Prometheus, Alertmanager, Grafana, the Prometheus Operator, node-exporter, kube-state-metrics, default alert rules and dashboards.

I also made **my own Helm chart** for the app (`helm/kubewatch-app/`).

🗣️ **Say**
> "I installed the complete monitoring stack with one Helm command using the kube-prometheus-stack chart, pinned to version 93.11.0 so it installs the same way every time. My settings are in values.yaml – for example scrape every 15 seconds and keep data for 2 days. I also packaged my own app as a Helm chart."

📌 **Syllabus:** Unit III – Helm and chart management; Unit VI – automating Prometheus and Grafana with Helm.

---

### 3.11 Prometheus – collecting the numbers

🧠 **Understand**
Prometheus is like a **doctor who checks every patient's pulse every 15 seconds** and writes it in a notebook.
- **Pull model:** Prometheus goes and collects ("scrapes") the numbers from each target. If it can't reach a target, it records `up = 0` – that's how we know something is down.
- It stores the numbers over time (time-series database).
- It checks the alert rules.

**Where the numbers come from:**
| Source | Gives |
|--------|-------|
| My app | requests, errors, response time, Java memory |
| **node-exporter** | the machine's CPU, memory, disk, network |
| **kube-state-metrics** | Kubernetes status: pod ready?, restarts, replicas, HPA |
| **kubelet / cAdvisor** | CPU and memory used by each pod |

**How Prometheus finds my pods – ServiceMonitor:**
I wrote a **ServiceMonitor** (a Kubernetes object) that says: "scrape the Service with label `app: kubewatch-app`, path `/actuator/prometheus`, every 15 s". The **Prometheus Operator** reads it and configures Prometheus. When new pods appear (autoscaling, self-healing), Prometheus finds them **automatically**. I never edited Prometheus's config file by hand.

**Types of metrics:**
- **Counter** – only goes up (total requests). Use `rate()` to get "per second".
- **Gauge** – goes up and down (memory used).
- **Histogram** – groups values into buckets, so we can calculate **p95** (95 % of requests are faster than this).

🗣️ **Say**
> "Prometheus scrapes my app every 15 seconds. It discovers the pods automatically through a ServiceMonitor, which the Prometheus Operator turns into configuration. It also collects node metrics from node-exporter, Kubernetes object metrics from kube-state-metrics and container metrics from cAdvisor. In Prometheus, both my pods show as UP."

📌 **Syllabus:** Unit IV – Prometheus architecture, configuring Prometheus in Kubernetes, metrics collection and service discovery.

---

### 3.12 PromQL – asking Prometheus questions

🧠 **Understand**
PromQL is the language to ask Prometheus questions. Learn these four:

1. **Requests per second, per pod**
   `sum by (pod) (rate(http_server_requests_seconds_count{uri!~"/actuator.*"}[1m]))`
   → `rate` = per-second speed; `sum by (pod)` = one line per pod; `uri!~"/actuator.*"` = ignore health-check traffic.

2. **Error percentage**
   errors per second ÷ all requests per second → alert if more than 0.1 (10 %).

3. **p95 response time**
   `histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket[5m])))`
   → 95 % of requests are faster than this value.

4. **Is the app completely down?**
   `(sum(up{job="kubewatch-app"}) or vector(0)) == 0`
   → `or vector(0)` is needed because when there are zero pods, there is no data at all – without it the alert would never fire.

🗣️ **Say**
> "For example, the error-rate alert divides 5xx requests per second by all requests per second. I exclude `/actuator` requests because health checks always succeed and would hide real errors."

📌 **Syllabus:** Unit V – PromQL.

---

### 3.13 Alerts and Alertmanager – the alarm system

🧠 **Understand**
- **Alert rules** (in Prometheus) = "when should the alarm ring?" Example: error rate above 10 % for 2 minutes.
- `for: 2m` = the problem must continue for 2 minutes (so a tiny spike doesn't ring the alarm).
- Alert states: **inactive → pending** (problem seen, waiting 2 min) **→ firing** (sent to Alertmanager) **→ resolved**.
- **Alertmanager** = the **receptionist** who decides who to call and how:
  - **Grouping** – many similar alerts → one message.
  - **Inhibition** – if a critical alert is ringing, hide the smaller related warnings.
  - **Routing** – send to the right **receiver** (email, Slack, webhook…). Mine sends to my app's webhook, which logs "ALERT FIRING".

**My 10 alert rules:** AppDown, HighErrorRate, HighLatency, HighCPU, HighMemory, JVMHeapHigh, PodRestarted, PodCrashLooping, PodNotReady, ReplicasMismatch.

**One clever detail:** the *AppDown* alert is not sent to the app, because an app that is down can't receive a message. In a real company it would go to email or a phone.

🗣️ **Say**
> "I wrote 10 alert rules as a PrometheusRule. Prometheus checks them every 15 seconds. In my demo I inject errors, the HighErrorRate alert goes pending, then firing after about 2.5 minutes, Alertmanager groups it and delivers it to my app's webhook, and the app log shows 'ALERT FIRING'."

📌 **Syllabus:** Unit V – Alertmanager setup and alerting rules.

---

### 3.14 Grafana – the TV screen

🧠 **Understand**
Grafana is the **screen that shows the numbers as graphs**.
- It connects to Prometheus as a **data source** (done automatically).
- My dashboard is saved as a JSON file in Git and loaded automatically from a ConfigMap (**dashboard as code** – that's also my **backup**).
- 4 sections: application health, HTTP traffic and latency, Java memory, pod CPU and memory. Plus built-in dashboards for the machine (node).
- On AWS, visitors can **view** Grafana without logging in, but **cannot change** anything.

🗣️ **Say**
> "Grafana uses Prometheus as its data source. My dashboard shows the application status, request rate, p95 latency, errors, JVM memory and pod CPU and memory. It is stored as JSON in Git and loaded automatically, so it is version-controlled and easy to restore."

📌 **Syllabus:** Unit IV – Grafana, connecting Grafana with Prometheus, dashboards; Unit V – CPU/memory dashboards, visualization best practices; Unit VI – backup of dashboards.

---

### 3.15 My own web dashboard

🧠 **Understand**
Besides Grafana, I built a dashboard inside my app (`localhost:8080`). It asks Prometheus questions (PromQL) and shows: health banner, number of pods, requests per second, error rate, response time, CPU, memory, a pod table, active alerts – and **buttons to run every demo**.

🗣️ **Say**
> "I also built a custom dashboard that queries the Prometheus API directly. It has buttons to send traffic, inject errors, add CPU load and break the health checks, so I can show each Kubernetes feature live."

---

### 3.16 Automation scripts

🗣️ **Say**
> "Everything is automated. `setup.bat` creates the cluster, builds the image, deploys the app and installs the monitoring stack. `verify.bat` checks 19 things and says PASS or FAIL. `demo.bat` runs every scenario. `port-forward.bat` opens the four web pages and reconnects automatically. For AWS, `aws-up.ps1` creates the cloud server and deploys everything."

📌 **Syllabus:** Unit VI – automation; Unit II – managing clusters.

---

### 3.17 AWS – putting it on the internet

🧠 **Understand**
On my laptop, only I can see the project. So I rented a **cloud computer (EC2)** from AWS and ran the same project there.
- **EC2** = a computer in Amazon's data centre (mine: 2 CPU, 8 GB, Ubuntu Linux, in Mumbai).
- **Security Group** = its **firewall**: only the dashboard (8080) and Grafana (3000) are public; remote login (SSH) only from my network.
- **cloud-init** = a script that runs on the first start and installs Docker, Minikube, kubectl and Helm.
- **systemd** = Linux's service manager; it starts everything again automatically when the server restarts.
- Cost about $0.10 per hour from **Free Tier credits**; I stop it when not using it.
- **Auto-stop:** the server **stops itself 30 minutes after it starts**, so it can never run (and cost money) by mistake. If I need more time: `aws-extend.ps1`.

**Why EC2 and not EKS?** EKS is AWS's managed Kubernetes, but it isn't free. Minikube on EC2 fits the Free Tier and uses the same Kubernetes API.

🗣️ **Say**
> "To make it public, I deployed the same project on an AWS EC2 server using the AWS CLI. A cloud-init script installs the tools, my setup script deploys everything, and systemd services publish the dashboard and Grafana. The Security Group allows only those two ports publicly. Prometheus stays private because it has no login. I chose EC2 instead of EKS to stay within the Free Tier – the same manifests would work on EKS."

📌 **Syllabus:** Unit I – EKS comparison; Unit III – load balancing (in context); Unit VI – securing monitoring tools.

---

## PART 4 – SYLLABUS: HOW EACH UNIT CONNECTS TO MY PROJECT

Say: *"My project covers every unit of the syllabus."* Then use this table.

| Unit | Topic in syllabus | What I can show / say |
|------|------------------|----------------------|
| **I** | Containerization, Docker | Multi-stage Dockerfile, non-root image |
| **I** | Kubernetes architecture & objects | Explain demos with scheduler, controllers, kubelet, kube-proxy; Pods, ReplicaSets, Deployments, Namespaces |
| **I** | Minikube vs kubeadm vs EKS | Why I chose Minikube; EKS as the production path |
| **II** | kubectl & contexts | `kubectl config current-context` → minikube |
| **II** | YAML manifests, labels, selectors, annotations | `k8s/deployment.yaml`; `app: kubewatch-app` label; change-cause annotation |
| **II** | ConfigMaps (Secrets) | `kubewatch-config` ConfigMap; Grafana password in a Secret created by Helm |
| **II** | RBAC | Prometheus has a ClusterRole (created by Helm) to discover pods |
| **III** | Services | ClusterIP + load balancing 47/53 |
| **III** | HPA, requests & limits | Scale 2 → 3 under CPU load |
| **III** | Helm | One-command monitoring stack; my own chart |
| **III** | Best practices | Probes, limits, 2 replicas, zero-downtime update, graceful shutdown |
| **IV** | Prometheus architecture & installation | Pull model, Helm install, Operator |
| **IV** | Service discovery | ServiceMonitor → 2/2 targets UP |
| **IV** | Grafana + dashboards | KubeWatch dashboard, data source |
| **V** | PromQL | Error ratio, p95, `or vector(0)` |
| **V** | Alertmanager & rules | 10 rules, grouping, inhibition, webhook |
| **V** | Node, pod, container metrics | node-exporter, kube-state-metrics, cAdvisor |
| **VI** | Helm + Operators automation | Whole stack as code |
| **VI** | Security | Read-only Grafana, private Prometheus, firewall |
| **VI** | Backup, retention | Dashboard JSON in Git; 2-day retention |
| **VI** | Troubleshooting | The problems I solved (Part 6) |

**Topics I did not implement – say this honestly:**
> "kubeadm, EKS, Ingress and Persistent Volumes are not in my project because they need multiple machines or paid cloud services. I understand them – for example, on EKS I would use a LoadBalancer Service and an EBS volume for Prometheus – and they are my future scope."

---

## PART 5 – THE LIVE DEMO (what to do and what to say)

| # | Do this | Say this |
|---|---------|----------|
| 1 | Open the KubeWatch dashboard | "Live data from Prometheus: 2 pods ready, requests, errors, latency, CPU, memory." |
| 2 | Prometheus → Status → Target health | "Prometheus found both pods automatically – 2/2 UP." |
| 3 | Open Grafana | "Grafana dashboard reading from Prometheus." |
| 4 | Click **Send traffic** | "Requests go through the Service and are split between the pods." |
| 5 | Click **Inject 5xx errors**, wait ~2.5 min (do 6 meanwhile) | "Error rate goes above 10 %, the alert goes pending, then firing." |
| 6 | Delete a pod: `kubectl delete pod <name> -n kubewatch` | "Kubernetes replaces it in about 20 seconds – self-healing." |
| 7 | Show the alert firing + app log `ALERT FIRING` | "Alertmanager delivered the alert." |
| 8 | Click **CPU load**, watch `kubectl get hpa -n kubewatch -w` | "CPU above 70 %, after a minute the HPA adds a third pod." |
| 9 | Click **Fail liveness** | "Probe fails, kubelet restarts the container – restart count goes up." |
| 10 | `demo.bat` → 7 (rolling update) then 8 (rollback) | "New version with zero downtime, then rollback in one command." |

Before the demo: start the server (`aws-start.ps1`) or the laptop setup, and open all pages. Full steps are in `docs/DEMO_GUIDE.md`.

---

## PART 6 – PROBLEMS I SOLVED (teachers love these)

Pick 2–3 and tell them like stories:

1. **"The latency graph was empty."** Spring Boot didn't publish histogram buckets by default. I enabled them, and the p95 graph started working.
2. **"The 'app down' alert never fired."** When there are zero pods, Prometheus has no data at all, so `up == 0` was never true. I added `or vector(0)`.
3. **"The autoscaler kept 5 pods even with no traffic."** It used memory (Java never frees it) and the CPU request was too small, so Java's start-up looked like heavy load. I switched to CPU only, increased the request and added a 60-second waiting window.
4. **"CPU and memory graphs were empty on Minikube."** Minikube only reports usage per pod, not per container, so I changed the queries.
5. **"A quick burst of errors didn't trigger the alert."** Prometheus's `rate()` needs the number to rise across several checks, so I spread the errors over 90 seconds.
6. **"Alertmanager raised a critical 'failed to send' alert."** It was trying to tell a dead app that it was dead. I routed that alert elsewhere.
7. **"I couldn't connect to my AWS server."** My mobile network changes my IP address for each connection, so I allowed my network's IP range instead of one address.

🗣️ **Say**
> "The most interesting problem was the AppDown alert. When the app is scaled to zero, Prometheus has no 'up' data at all, so `up == 0` returns nothing and the alert never fires. I fixed it with `or vector(0)`."

---

## PART 7 – HARD QUESTIONS AND SHORT ANSWERS

| Question | Answer |
|----------|--------|
| Why Kubernetes and not just Docker? | Docker runs containers; Kubernetes manages many of them – self-healing, scaling, load balancing, rolling updates. |
| Why 2 replicas? | High availability: if one fails, the other serves; needed for zero-downtime updates. |
| Why monitoring if Kubernetes self-heals? | Self-healing hides problems; monitoring shows them and alerts humans when automation isn't enough. |
| Pull vs push? | Prometheus pulls; a target that can't be reached shows `up = 0`. |
| Why the Prometheus Operator? | Monitoring is configured with Kubernetes objects (ServiceMonitor, PrometheusRule) instead of editing config files. |
| What is a histogram for? | To calculate percentiles like p95 across all pods. |
| What does `for: 2m` mean? | The condition must last 2 minutes before the alert fires – avoids false alarms. |
| Where do alerts go? | Alertmanager → my app's webhook (logged and counted). In production: email, Slack or pager. |
| How is the update zero-downtime? | A new pod must pass the readiness check before an old pod is removed (maxUnavailable 0). |
| How does rollback work? | The old ReplicaSet is kept; `kubectl rollout undo` brings it back. |
| Why is Alertmanager "cluster disabled"? | I run one copy; clustering is for several copies (high availability). |
| What would you improve? | EKS, Ingress with HTTPS, persistent storage for Prometheus, Secrets/RBAC, email/Slack alerts, logs with Loki, traces with OpenTelemetry. |

More questions with answers: `docs/VIVA_NOTES.md`, section 18 and 19.9.

---

## PART 8 – YOUR CLOSING LINE

> "To summarise: KubeWatch takes an application from code to a container, deploys it on Kubernetes with health checks, autoscaling and zero-downtime updates, and monitors it end to end with Prometheus, Grafana and Alertmanager – all installed as code with Helm and automated with scripts. I demonstrated every feature live, and the same platform runs on AWS so it can be opened from any browser. Thank you."

---

### Quick memory card (read just before going in)
- **Docker** = lunchbox · **Kubernetes** = manager · **Pod** = worker · **Deployment** = keeps 2 workers + safe updates · **Service** = reception desk · **HPA** = extra staff when busy · **Probes** = health checks · **Helm** = installer · **Prometheus** = doctor checking pulse every 15 s · **ServiceMonitor** = list of patients · **Alertmanager** = receptionist for alarms · **Grafana** = TV screen
- Numbers: **2–5 pods**, **70 % CPU**, **15 s scrape**, **2-day retention**, **10 alert rules**, **47/53 split**, **~20 s self-healing**, **2 → 3 pods**, **~2.5 min alert**, **41 s rolling update**
