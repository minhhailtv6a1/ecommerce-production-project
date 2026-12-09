# Gợi ý danh mục và tìm kiếm sản phẩm bằng ảnh

Đồ án môn **Phân tích và Nhận dạng mẫu** của nhóm 05, Trường Đại học Sài Gòn. Nhóm ứng dụng học sâu để giải quyết hai bài toán trên website thương mại điện tử.

## Bài toán 1. Gợi ý danh mục sản phẩm cho quản trị viên

Khi quản trị viên đăng sản phẩm mới, hệ thống nhận ảnh sản phẩm và gợi ý 5 danh mục có xác suất cao nhất để quản trị viên chọn.

- **Dataset** — E-commerce Product Dataset gồm 105.392 ảnh huấn luyện có nhãn thuộc 42 danh mục. [Link Kaggle](https://www.kaggle.com/datasets/kennethrithvik/shopee) · [File ZIP dùng trong các notebooks](https://drive.google.com/file/d/1B-6z-XwRaEIUuYJXk4qkaKiidw7s91Zf/view) · [Danh sách 42 danh mục](backend/data/categories.csv)
- **Phương pháp** — Huấn luyện và so sánh AlexNet, ResNet50 và Vision Transformer (ViT). Nhóm chọn ViT vì danh mục đúng xuất hiện trong 5 gợi ý ở 95,62% số ảnh trên tập thẩm định.
- **Notebook huấn luyện** — [AlexNet](backend/notebooks/%5BPR%5D00_clothes_categotry_classification_alexnet_model_.ipynb) · [ResNet50](backend/notebooks/pr-resnet50-v2.ipynb) · [ViT](backend/notebooks/par-train-model-vit.ipynb)

## Bài toán 2. Tìm sản phẩm tương đồng bằng ảnh cho người mua

Người mua tải lên một ảnh tham khảo và nhận danh sách sản phẩm trong cửa hàng, xếp từ giống ảnh nhất đến ít giống hơn.

- **Dataset** — Nhóm lấy 200 ảnh từ mỗi danh mục của E-commerce Product Dataset để tạo 8.400 sản phẩm minh họa. [Dữ liệu sản phẩm](backend/data/README.md) · [Danh sách ảnh](backend/data/product_images.csv)
- **Phương pháp** — OpenCLIP ViT-B-32 mã hóa ảnh sản phẩm và ảnh truy vấn thành vector 512 chiều. Pinecone tìm các ảnh gần nhất theo độ tương đồng cosine, sau đó hệ thống loại sản phẩm trùng và trả kết quả theo thứ hạng.
- **Mã nguồn** — [Lập chỉ mục ảnh sản phẩm](backend/scripts/ingest_pinecone_images.py) · [Tìm kiếm bằng ảnh](backend/app/services/image_search.py)

## Hướng dẫn chạy repo

### 1. Chuẩn bị môi trường

Cần có Git, Docker Desktop với Docker Compose v2, một dự án Supabase (PostgreSQL và Storage) và một index Pinecone 512 chiều dùng độ tương đồng cosine.

```bash
git clone https://github.com/minhhailtv6a1/ecommerce-production-project.git
cd ecommerce-production-project
```

Khởi động Docker Desktop. Chạy các lệnh Compose bên dưới tại thư mục gốc của repo.

### 2. Cấu hình biến môi trường

Sao chép [cấu hình mẫu backend](backend/.env.example) và [cấu hình mẫu frontend](frontend/.env.example). Trên Windows PowerShell, chạy hai lệnh sau. Trên macOS, Linux hoặc Git Bash, thay `Copy-Item` bằng `cp`.

```powershell
Copy-Item backend/.env.example backend/.env
Copy-Item frontend/.env.example frontend/.env
```

| Tệp             | Giá trị cần thiết                                                                                                                                                                                                                               |
| --------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `backend/.env`  | Điền thông tin kết nối PostgreSQL (`SUPABASE_DB_*`), Storage (`SUPABASE_URL`, `SUPABASE_SECRET_KEY`, `SUPABASE_STORAGE_BUCKET`), khóa API, tên index và namespace Pinecone. Đặt `JWT_SECRET` thành chuỗi ngẫu nhiên riêng dài ít nhất 32 ký tự. |
| `frontend/.env` | Giữ cấu hình mẫu khi chạy trên máy cá nhân. Docker Compose dùng `http://localhost:8000/api/v1` khi build frontend. Nếu đổi địa chỉ API, sửa `NEXT_PUBLIC_API_BASE_URL` trong [docker-compose.yml](docker-compose.yml) và build lại.             |

### 3. Chuẩn bị mô hình phân loại

Để dùng chức năng gợi ý danh mục, lấy các mô hình đã đóng gói từ nhóm. Đặt `manifest.json` và `model.pth` của từng mô hình trong `backend/artifacts/classifiers/<model_id>/1.0.0/`, với `<model_id>` là `alexnet`, `resnet50` hoặc `vit`.

Nếu dùng checkpoint huấn luyện của ResNet50 và ViT, đặt `resnet50/manifest.json`, `resnet50/model.pth` và `Model-ViT/run_best.pt` dưới `backend/artifacts/models/`. Từ thư mục gốc, chạy lệnh sau để đóng gói cả hai mô hình.

```bash
docker compose run --rm --build backend python -m scripts.prepare_classifier_artifacts
```

### 4. Khởi động ứng dụng

```bash
docker compose up -d --build
docker compose ps
```

Mở [website](http://localhost:3000), [trang kiểm tra backend](http://localhost:8000/api/v1/health) hoặc [tài liệu API](http://localhost:8000/docs). Lần đầu tìm kiếm bằng ảnh, backend tải trọng số OpenCLIP và lưu vào `backend/artifacts/clip-cache/`.

### 5. Khởi tạo dữ liệu khi dùng Supabase mới

Chạy lần lượt để tạo bảng người dùng, nhập dữ liệu sản phẩm mẫu, bổ sung các bảng quản trị và tạo bảng giỏ hàng, đơn hàng. Có thể bỏ `--apply` để xem trước từng bước.

```bash
docker compose exec backend python -m scripts.create_auth_schema --apply
docker compose exec backend python -m scripts.insert_data --apply
docker compose exec backend python -m scripts.migrate_admin_catalog_schema --apply
docker compose exec backend python -m scripts.create_commerce_schema --apply
```

Để hiển thị ảnh và tìm kiếm trên dữ liệu mẫu, giải nén bộ ảnh, đặt `INGEST_DATASET_PATH` trỏ tới thư mục `train/` từ môi trường chạy script, rồi tải ảnh lên Supabase Storage và lập chỉ mục trên Pinecone. [Hướng dẫn nạp ảnh và vector](backend/scripts/README.md)

Để thử chức năng gợi ý danh mục, đăng ký tài khoản trên website rồi cấp quyền quản trị bằng lệnh dưới đây. Thay `admin@example.com` bằng email vừa đăng ký, đăng nhập lại và mở **Thêm sản phẩm → Dùng AI gợi ý danh mục**.

```bash
docker compose exec backend python -m scripts.manage_user_role --email admin@example.com --role admin --apply
```

### Vận hành và tài liệu

- Xem log của hai dịch vụ bằng `docker compose logs -f --tail=100 backend frontend`.
- Sau khi thay checkpoint, chạy `docker compose restart backend`. Khi kết thúc, chạy `docker compose down`.
- [Hướng dẫn backend](backend/README.md) · [Hướng dẫn frontend](frontend/README.md) · [Các script vận hành](backend/scripts/README.md) · [Kiến trúc triển khai AWS](docs/aws_architecture.md)
