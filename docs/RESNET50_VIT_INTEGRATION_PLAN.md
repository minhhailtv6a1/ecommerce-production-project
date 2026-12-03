# Demo ResNet50 và ViT trên màn hình AlexNet

**Mục tiêu:** Tại `/admin/products/new`, admin tải một ảnh, chọn ResNet50 hoặc ViT và bấm **Dùng AI gợi ý danh mục** để xem 5 danh mục do model đã chọn dự đoán. Dùng **GPT-6.0 Sol** cho cả hai prompt dưới đây, theo thứ tự.

## 1. Backend — thêm hai model vào registry

Registry đã biết hai ID `resnet50` và `vit`, nhưng hiện chỉ khởi tạo được AlexNet. Phần cần viết là hai adapter và đoạn chọn adapter trong `backend/app/classifiers/registry.py`.

| Model | Trọng số trong `backend/artifacts/models/` | Cách dựng model và xử lý ảnh |
| --- | --- | --- |
| ResNet50 | `resnet50/model.pth` là state dict trực tiếp | Theo `pr-resnet50-v2.ipynb`. Dùng ResNet50 với `fc = Dropout(0.5) → Linear(2048, 42)`. Ảnh RGB, resize 224×224 bilinear, chuẩn hóa theo mean/std trong `resnet50/manifest.json`. |
| ViT | `Model-ViT/run_best.pt` chứa state dict ở khóa `model` | Theo phần dự đoán ảnh đơn trong `par-train-model-vit.ipynb`. Dùng ViT custom base, patch 16. Ảnh RGB, resize 224×224 bicubic, mean và std đều bằng 0.5 trên mỗi kênh. |

**Prompt 1 · GPT-6.0 Sol · medium**

> Đọc `backend/Agents.md` trước. Tích hợp hai checkpoint theo bảng ở mục 1 của `RESNET50_VIT_INTEGRATION_PLAN.md`. Dùng `backend/app/classifiers/alexnet.py` làm mẫu cho `resnet50.py` và `vit.py`. Chuẩn bị mỗi model một thư mục `backend/artifacts/classifiers/<model_id>/1.0.0/` có `model.pth` đóng gói dưới khóa `model_state_dict` và `manifest.json` theo mẫu AlexNet. Ghi SHA-256 của file đã đóng gói và ánh xạ đúng 42 lớp theo thứ tự huấn luyện của từng model, giữ ID dạng chuỗi như `"00"`. Nối hai adapter vào registry để load khi được chọn. Chạy được trên CPU với `eval()` và trả 42 logits thô cho service hiện tại tính top-5. Dùng lại API admin của AlexNet.

## 2. Frontend — demo trên form tạo sản phẩm

Form hiện có bộ chọn đọc trạng thái khả dụng từ `GET /api/v1/admin/classifiers` và gửi `model_id` tới `POST /api/v1/admin/classification/predict`. Khi backend nhận hai model, form có thể dùng chúng ngay.

**Prompt 2 · GPT-6.0 Sol · low**

> Đọc `frontend/AGENTS.md` trước, rồi đọc `backend/Agents.md`, `backend/README.md` và route admin classification để nắm contract. Sau bước backend, khởi động lại backend để registry nhận hai model. Dùng trang `/admin/products/new`, bộ chọn model và nút gợi ý sẵn có. Chỉ sửa frontend nếu có chỗ khiến chọn model, gửi đúng `model_id` hoặc hiển thị kết quả bị lỗi. Demo bằng cùng một ảnh theo các thao tác dưới đây.

**Demo xong khi:**

1. Đăng nhập admin, mở trang tạo sản phẩm và chọn một ảnh quần áo.
2. Chọn **ResNet50**, bấm **Dùng AI gợi ý danh mục** và thấy 5 gợi ý từ ResNet50.
3. Giữ nguyên ảnh, đổi sang **ViT**, bấm lại và thấy 5 gợi ý từ ViT. Admin chọn được danh mục mong muốn như khi dùng AlexNet.
