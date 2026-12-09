# AWS Architecture – Image-Search E-commerce (bản đồ án, ~100–200 người dùng đồng thời)

> Phiên bản này thay thế bản cũ (dùng RDS + S3 + NAT). Đồ án hiện dùng **Supabase** (PostgreSQL + Storage) và **Pinecone** (vector DB) là dịch vụ ngoài, nên AWS chỉ cần lo phần **chạy container + load balancer + lưu secret**.
> Không dùng CloudWatch / CloudTrail / GuardDuty / Config / NAT Gateway / RDS / S3.

## 1. Đối chiếu bản cũ với đồ án hiện tại

| Mục trong bản cũ | Vấn đề | Quyết định |
| --- | --- | --- |
| RDS PostgreSQL | Code dùng Supabase Postgres (`SUPABASE_DB_*`) | **Bỏ RDS**, không cần subnet DB / SG RDS |
| S3 bucket | Ảnh sản phẩm nằm ở Supabase Storage | **Bỏ S3** |
| 6 subnet (public/app/db) + NAT Gateway | NAT ~$33/tháng + phí data, chỉ để backend ra internet (Supabase, Pinecone) | **Chỉ 2 public subnet**, task có public IP nhưng SG chỉ cho ALB đi vào. Không NAT |
| `private-rt` trỏ NAT | Không còn private subnet | Bỏ |
| SG Backend `Out: RDS 5432` | Không còn RDS | Backend outbound `443` ra internet (Supabase pooler, Pinecone, HuggingFace) |
| ALB → Frontend `3000`, Backend `8000` | Đúng cổng, nhưng thiếu quy tắc routing | **1 ALB**, rule `/api/*` → backend, còn lại → frontend |
| Thiếu Secrets Manager | `.env` chứa key không được đóng vào image | Thêm **1 secret** (JSON) |
| Thiếu IAM role | ECS cần pull ECR + đọc secret | Thêm **task execution role** |
| Thiếu mục trọng số model | `backend/.dockerignore` cũ **loại `*.pth`/`*.pt`** → ECS không có volume mount như docker-compose → classifier AlexNet/ResNet50/ViT sẽ `MODEL_NOT_AVAILABLE` | Đã sửa `.dockerignore`: **đóng trọng số vào image** (~1.1 GB classifier + ~0.35 GB CLIP cache) |
| `NEXT_PUBLIC_API_BASE_URL` bị nhúng lúc build | Không biết DNS của ALB trước khi build | Dùng đường dẫn tương đối `/api/v1` (cùng origin → không cần CORS, không phụ thuộc DNS) |

## 2. Sơ đồ

```mermaid
flowchart LR
  U["Trình duyệt (100-200 user)"] -->|HTTP 80| ALB["ALB (internet-facing, 2 AZ)"]
  ALB -->|"/api/* → :8000"| BE["ECS Fargate: backend x4 (2 vCPU / 8 GB)"]
  ALB -->|"default → :3000"| FE["ECS Fargate: frontend x2 (0.5 vCPU / 1 GB)"]
  BE -->|"5432/6543 TLS"| SB[("Supabase Postgres pooler (eu-west-1)")]
  BE -->|443| ST["Supabase Storage"]
  BE -->|443| PC["Pinecone (us-east-1)"]
  BE -.->|"lúc khởi động"| SM["Secrets Manager"]
  ECR["ECR (2 repo)"] -.->|pull image| BE
  ECR -.->|pull image| FE
```

## 3. Region

**`eu-west-1` (Ireland)** – cùng region với Supabase pooler (`aws-0-eu-west-1.pooler.supabase.com`) để mỗi request DB ~1–2 ms thay vì ~170 ms nếu đặt ở Singapore. (Pinecone ở `us-east-1` – chấp nhận ~80 ms mỗi lần tìm ảnh.)

## 4. Tài nguyên cần tạo

### 4.1 VPC
- 1 VPC `10.0.0.0/16` (bật DNS hostnames).
- 2 public subnet: `public-a` (eu-west-1a), `public-b` (eu-west-1b), `MapPublicIpOnLaunch = true`.
- 1 Internet Gateway; 1 route table `public-rt` (`0.0.0.0/0 → IGW`) gắn vào 2 subnet.
- **Không NAT Gateway, không VPC endpoint.**

### 4.2 Security Groups
| SG | Inbound | Outbound |
| --- | --- | --- |
| `alb-sg` | TCP 80 từ `0.0.0.0/0` (thêm 443 nếu có domain + ACM) | TCP 3000 và 8000 tới `frontend-sg`, `backend-sg` |
| `frontend-sg` | TCP 3000 **chỉ từ `alb-sg`** | All (cần pull ECR) |
| `backend-sg` | TCP 8000 **chỉ từ `alb-sg`** | TCP 443 + 5432 + 6543 tới `0.0.0.0/0` |

### 4.3 ECR
- 2 repository: `ecommerce/backend`, `ecommerce/frontend` (scan on push: tắt; lifecycle: giữ 3 image gần nhất để khỏi tốn phí lưu trữ).
- Image backend ≈ 3–4 GB (torch CPU + trọng số). Push lần đầu hơi lâu, các lần sau chỉ đẩy layer thay đổi.

### 4.4 Secrets Manager (1 secret JSON, ~$0.40/tháng)
Tên: `ecommerce/backend`
```json
{
  "SUPABASE_DB_PASSWORD": "...",
  "SUPABASE_SECRET_KEY": "sb_secret_...",
  "PINECONE_API_KEY": "...",
  "JWT_SECRET": "chuỗi hex 64 ký tự mới"
}
```
Task definition tham chiếu từng khóa dạng `arn:aws:secretsmanager:eu-west-1:<acct>:secret:ecommerce/backend-XXXXXX:SUPABASE_DB_PASSWORD::`.

### 4.5 IAM
- `ecsTaskExecutionRole`: policy `AmazonECSTaskExecutionRolePolicy` + inline `secretsmanager:GetSecretValue` đúng ARN secret ở trên.
- Task role: **không cần** (backend không gọi dịch vụ AWS nào).

### 4.6 ECS (Fargate)
- 1 cluster `ecommerce` (Container Insights **tắt**).
- **Task logging: không cấu hình** (không dùng CloudWatch). Nếu cần gỡ lỗi, xem ghi chú ở mục 8.

| Service | Task definition | Số task | Health check |
| --- | --- | --- | --- |
| `backend` | 2 vCPU / 8 GB, port 8000, `linuxParameters` mặc định | **4** (2 task mỗi AZ) | ALB: `GET /api/v1/health` |
| `frontend` | 0.5 vCPU / 1 GB, port 3000 | **2** (1 task mỗi AZ) | ALB: `GET /` |

- `awsvpcConfiguration`: 2 public subnet, `assignPublicIp = ENABLED`, SG tương ứng.
- `healthCheckGracePeriodSeconds`: backend `120`, frontend `30`.
- Deployment: `minimumHealthyPercent=100`, `maximumPercent=200` (rolling, không gián đoạn).
- **Số task cố định, không Auto Scaling** (auto scaling bắt buộc tạo CloudWatch alarm). Cần tăng/giảm thì `aws ecs update-service --desired-count N`.

### 4.7 ALB
- 1 Application Load Balancer internet-facing, 2 public subnet, `alb-sg`, **idle timeout 120 s**.
- Listener HTTP 80:
  - Rule priority 10: path `/api/*` → target group `tg-backend` (HTTP 8000, health `/api/v1/health`, healthy 2 / unhealthy 3, interval 15 s).
  - Default → target group `tg-frontend` (HTTP 3000, health `/`).
- Target type `ip`, deregistration delay `30 s`.
- Không có domain → chỉ HTTP. Có domain thì thêm ACM + listener 443 + redirect 80→443 (miễn phí chứng chỉ).

## 5. Vì sao đủ cho 100–200 người dùng đồng thời

- Phần lớn người dùng chỉ duyệt sản phẩm / giỏ hàng (nhẹ, chủ yếu chờ Supabase). Phần nặng là **tìm bằng ảnh (CLIP trên CPU)** và **gợi ý danh mục (AlexNet/ResNet50/ViT)**.
- Một task 2 vCPU xử lý ~3–5 lượt tìm ảnh/giây → 4 task ≈ 12–20 lượt/giây, đủ cho lớp bấm đồng thời. Bộ phân loại giới hạn `CLASSIFIER_MAX_CONCURRENCY=1` mỗi task, quá tải trả 429 `CLASSIFIER_BUSY` thay vì treo.
- 8 GB RAM/task để chứa CLIP + 1–3 model PyTorch (~0.5–1.5 GB) mà không bị OOM kill.
- Rải 2 AZ: mất 1 AZ vẫn còn một nửa năng lực.
- **Đã sửa 2 điểm nghẽn trong code** (bắt buộc cho kịch bản này):
  1. `POST /image-search/search` là `async def` nhưng chạy CLIP/Pinecone/Postgres đồng bộ → chặn event loop, health check của ALB timeout, task bị kill hàng loạt. Đã bọc `run_in_threadpool`.
  2. Backend mở 1 kết nối Postgres cho mỗi request. Dùng Supabase **Transaction pooler cổng 6543** (hàng trăm client) thay vì Session pooler 5432 (rất ít slot); thêm `prepare_threshold=None` để tương thích.

## 6. Biến môi trường backend khi chạy trên ECS

Biến thường (đặt trực tiếp trong task definition):

```
APP_ENV=production
API_PREFIX=/api/v1
CORS_ORIGINS=["http://<ALB_DNS_NAME>"]
CLASSIFIER_ARTIFACT_ROOT=artifacts/classifiers
CLASSIFIER_DEVICE=cpu
CLASSIFIER_DEFAULT_MODEL=none
CLASSIFIER_TOP_K=5
CLASSIFIER_MAX_TOP_K=10
CLASSIFIER_MAX_CONCURRENCY=1
CLIP_DEVICE=cpu
CLIP_CACHE_DIR=/app/artifacts/clip-cache
IMAGE_SEARCH_DEFAULT_LIMIT=50
IMAGE_SEARCH_MAX_LIMIT=50
IMAGE_SEARCH_TOP_K=50
SUPABASE_DB_HOST=aws-0-eu-west-1.pooler.supabase.com
SUPABASE_DB_PORT=6543        # Transaction pooler
SUPABASE_DB_NAME=postgres
SUPABASE_DB_USER=postgres.<project-ref>
SUPABASE_DB_SSL_MODE=require
SUPABASE_URL=https://<project-ref>.supabase.co
SUPABASE_STORAGE_BUCKET=<bucket>
SUPABASE_STORAGE_BUCKET_PUBLIC=false
PINECONE_INDEX_NAME / PINECONE_NAMESPACE / PINECONE_VECTOR_FIELD / PINECONE_DIMENSION / PINECONE_METRIC / PINECONE_CLOUD / PINECONE_REGION  (copy từ backend/.env)
JWT_ALGORITHM=HS256, JWT_ISSUER, JWT_AUDIENCE, JWT_ACCESS_TOKEN_EXPIRE_MINUTES
```

Biến bí mật (lấy từ Secrets Manager): `SUPABASE_DB_PASSWORD`, `SUPABASE_SECRET_KEY`, `PINECONE_API_KEY`, `JWT_SECRET`.

Frontend: build với `--build-arg NEXT_PUBLIC_API_BASE_URL=/api/v1`.

## 7. Quy trình triển khai

1. Cấu hình CLI: `aws configure --profile ecommerce` (Region `eu-west-1`) bằng IAM access key; không đưa key vào repo.
2. Điền `deploy/aws/aws.env` (copy từ `aws.env.example`).
3. Tạo VPC, subnet, IGW, route table, SG (mục 4.1–4.2).
4. Tạo secret `ecommerce/backend` (4.4) và role (4.5).
5. Tạo 2 repo ECR; build & push:
   - `docker build -t <acct>.dkr.ecr.eu-west-1.amazonaws.com/ecommerce/backend:v1 backend`
   - `docker build --build-arg NEXT_PUBLIC_API_BASE_URL=/api/v1 -t .../ecommerce/frontend:v1 frontend`
6. Tạo ALB + 2 target group + rule (4.7).
7. Tạo cluster, 2 task definition, 2 service (4.6).
8. Lấy DNS của ALB → cập nhật `CORS_ORIGINS` trong task definition backend → deploy lại.
9. Smoke test: `GET http://<ALB>/api/v1/health`, mở `/`, thử tìm ảnh, đăng nhập admin.
10. Trước giờ kiểm tra: tăng lên 4 backend; xong buổi: `desired-count 0` cho cả hai service để không tốn tiền.

## 8. Chi phí ước tính (eu-west-1, chạy liên tục)

| Hạng mục | ~USD/giờ |
| --- | --- |
| 4 × backend (2 vCPU/8 GB) | 0.47 |
| 2 × frontend (0.5 vCPU/1 GB) | 0.05 |
| ALB | 0.03 + LCU |
| Secrets Manager + ECR | ~0.70 USD/tháng |
| **Tổng** | **≈ 0.55 USD/giờ ≈ 13 USD/ngày** |

Chỉ bật khi cần (scale về 0) → vài USD cho cả đợt test. Không có NAT/RDS nên không có chi phí nền đáng kể.

> **Ghi chú logging:** vì không bật CloudWatch nên không xem được log container sau khi task chết. Khi cần debug, tạm thêm `logConfiguration` awslogs vào task definition với retention 1 ngày rồi xoá sau; hoặc dùng `aws ecs execute-command` (cần task role + SSM channel – hiện chưa bật).

## 9. Hạn chế đã chấp nhận (do là đồ án)
- Chỉ HTTP nếu không có domain (mật khẩu đăng nhập đi qua HTTP, chỉ dùng tài khoản test).
- Task nằm ở public subnet (có public IP nhưng SG chỉ cho ALB).
- Không auto scaling, không log tập trung, không backup (dữ liệu nằm ở Supabase).
