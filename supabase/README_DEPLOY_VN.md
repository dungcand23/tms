# Deploy Supabase Edge Functions (Option B: Firebase Auth + Supabase DB)

Bạn đã set secrets trong Supabase Dashboard:
- URL (hoặc SUPABASE_URL)
- SERVICE_ROLE_KEY (hoặc SUPABASE_SERVICE_ROLE_KEY)
- FIREBASE_PROJECT_ID
- ATTACHMENTS_BUCKET = wms-attachments

Bucket Storage:
- wms-attachments (private)

## 1) Login Supabase CLI (Windows / PowerShell)

### Cách A (khuyên dùng): Device code 8 ký tự
1. Chạy:
   supabase login
2. Trình duyệt mở trang login. Đăng nhập xong, trang sẽ hiện **mã 8 ký tự** (ví dụ: ABCD1234).
3. Quay lại PowerShell, tại dòng:
   Enter your verification code:
   → dán **đúng 8 ký tự** đó rồi Enter.

> Lưu ý: ĐỪNG dán lệnh như `supabase link ...` vào chỗ verification code.

### Cách B: Dùng Personal Access Token (không cần device code)
1. Vào Supabase Dashboard (Account / Settings → Access Tokens) tạo token.
2. Set biến môi trường trong PowerShell:
   $env:SUPABASE_ACCESS_TOKEN="PASTE_TOKEN_HERE"
3. Kiểm tra:
   supabase projects list

## 2) Link project
Chạy trong thư mục project (có folder `supabase/`):
  supabase link --project-ref kofdmywlohskjmygrqyg

## 3) Deploy functions
Chạy:
  supabase functions deploy fb_me
  supabase functions deploy fb_sync
  supabase functions deploy fb_transport_upsert
  supabase functions deploy fb_attach_create
  supabase functions deploy fb_attach_sign_upload
  supabase functions deploy fb_attach_finalize
  supabase functions deploy fb_attach_sign_download
  supabase functions deploy fb_attach_delete

## 4) Test nhanh
- Đăng nhập app (Firebase) → gọi `fb_me`
- Sync: gọi `fb_sync` (pull_master=true lần đầu)
- Attachments: create → sign_upload → upload → finalize → sign_download → delete

Nếu deploy ok nhưng test fail:
- xem logs: Supabase Dashboard → Edge Functions → Logs
