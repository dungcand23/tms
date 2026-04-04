# Option B (Firebase Auth + Supabase Edge Functions)

Mục tiêu:
- **Firebase** chỉ dùng để Google Login → lấy **Firebase ID Token**.
- **Supabase (Postgres + Storage)** là backend chính.
- App **không** dùng Supabase Auth; mọi nghiệp vụ/sync đi qua **Edge Functions**.

---

## 1) Tạo Storage Bucket
- Bucket: **wms-attachments**
- **Private bucket** (không bật public)

Path chuẩn:
```
wh=<warehouse_code>/doc=<doc_id>/<attachment_id>_<filename>
```

---

## 2) Chạy SQL (đúng thứ tự)
Vào Supabase Dashboard → **SQL Editor** và chạy lần lượt:

1. `supabase_schema_phase9_final.sql`
2. `optionB_firebase_patch.sql`
3. `supabase_phase9_addons.sql`
4. `phase9_optionB_sync_perf_patch.sql` (khuyến nghị: index cho sync nhanh hơn)

⚠️ Không chạy file cũ kiểu `phase8_sync_extras.sql` (nếu có), vì schema/identity đã đổi.

---

## 3) Secrets (Edge Functions)
Vào Supabase Dashboard → **Edge Functions → Secrets** và set:

- `URL` = Supabase Project URL (vd: https://xxxx.supabase.co)
- `SERVICE_ROLE_KEY` = service_role key (chỉ nằm trên server)
- `FIREBASE_PROJECT_ID` = Firebase project id (vd: wmspro-7ef0c)
- `ATTACHMENTS_BUCKET` = `wms-attachments`

Ghi chú:
- Supabase secret key **không** cần prefix `SUPABASE_` (bạn đã set đúng).
- Verify Firebase token dùng JWKS public của Google → **không cần** Firebase service-account JSON.

---

## 4) Deploy Edge Functions
Repo có các function:
- `fb_me`
- `fb_sync`
- `fb_transport_upsert`
- `fb_attach_create`
- `fb_attach_sign_upload`
- `fb_attach_finalize`
- `fb_attach_sign_download`
- `fb_attach_delete`

`supabase/config.toml` đã set `verify_jwt = false` cho các function (vì Authorization header là Firebase token).

Deploy bằng Supabase CLI (khuyến nghị):
```bash
supabase login
supabase link --project-ref <PROJECT_REF>

supabase functions deploy fb_me
supabase functions deploy fb_sync
supabase functions deploy fb_transport_upsert
supabase functions deploy fb_attach_create
supabase functions deploy fb_attach_sign_upload
supabase functions deploy fb_attach_finalize
supabase functions deploy fb_attach_sign_download
supabase functions deploy fb_attach_delete
```

---

## 5) App Flutter
Trong Settings của app:
1) Nhập `Supabase URL` + `Anon key` → Save Config
2) Google Login
3) Bật `Enable Sync` → bấm `Sync Now`

Lần sync đầu:
- `fb_sync` sẽ auto-bootstrap quyền warehouse cho user nếu user chưa có warehouse nào.

