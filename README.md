# Music fill

PWA nghe nhạc cộng đồng sử dụng HTML/CSS/Vanilla JavaScript và Supabase JS v2 CDN.

## 1. Cấu hình Supabase
1. Tạo project tại Supabase.
2. Mở SQL Editor, chạy toàn bộ `schema.sql`.
3. Vào Authentication → Providers → Email và tắt **Confirm email** nếu muốn đăng nhập ngay sau đăng ký.
4. Vào Project Settings → API, lấy Project URL và anon/public key.
5. Mở `app.js`, thay:
   - `YOUR_SUPABASE_URL`
   - `YOUR_SUPABASE_ANON_KEY`
6. Không bao giờ đặt `service_role` key trong frontend.

## 2. Tạo tài khoản Admin
Đăng ký tài khoản bình thường trên ứng dụng. Sau đó chạy trong SQL Editor (đổi username):
```sql
update public.profiles
set role = 'admin'
where username_id = '@ten_admin';
```
Không cấp role admin từ trình duyệt.

## 3. Chạy ứng dụng
- Mở thư mục bằng VS Code.
- Dùng tiện ích Live Server để mở `index.html`, hoặc tải lên GitHub Pages.
- PWA/Service Worker cần HTTPS hoặc localhost.
- Không mở bằng `file://`.

## 4. Tính năng
- Email/password authentication, đăng ký avatar và kiểm tra username.
- Trang khám phá, tìm kiếm/gợi ý, lọc nhiều thể loại, grid/list.
- Playlist cá nhân, lượt nghe, trình phát đĩa than.
- Upload MP3/WAV/M4A/MP4/MOV và ảnh bìa.
- Follow, hồ sơ công khai, bài hát người dùng.
- Cài đặt hồ sơ, đổi mật khẩu có xác thực mật khẩu hiện tại.
- Admin: xem hồ sơ, khóa/mở khóa ở tầng ứng dụng, xóa bài hát.
- Media Session API và PWA shell cache.

## 5. Lưu ý bảo mật và giới hạn thực tế
- Bucket Storage là public để có thể phát nhạc bằng URL công khai. Không tải lên nội dung có bản quyền nếu bạn không có quyền.
- Khóa hồ sơ trong bản này là khóa ở tầng ứng dụng (các thao tác được bảo vệ bởi RLS/RPC). Để chặn đăng nhập Auth thực sự, cần Supabase Edge Function hoặc backend tin cậy gọi Admin API; tuyệt đối không đưa service_role key vào `app.js`.
- Xóa tài khoản Auth vĩnh viễn không thể thực hiện an toàn trực tiếp từ trình duyệt bằng anon key. Cần Edge Function có xác thực và kiểm tra quyền, sau đó gọi `auth.admin.deleteUser()`. Nút hiện tại hướng dẫn liên hệ admin thay vì giả lập xóa.
- Nếu xóa profile bằng SQL trực tiếp, auth user vẫn tồn tại trừ khi xóa qua Auth Admin API.
- Video MP4/MOV được lưu nguyên file và thử phát qua thẻ audio. Không phải mọi container/codec video đều được thẻ audio hỗ trợ; để tương thích tốt nhất hãy tải MP3/M4A/WAV.
- Phát nhạc nền phụ thuộc trình duyệt, hệ điều hành, chính sách tiết kiệm pin và trạng thái tab. Không thể đảm bảo phát sau khi đóng hẳn tab/trình duyệt.
- PWA cache chỉ cache vỏ ứng dụng; không cache API Supabase hay file nhạc.
- Bản này sử dụng URL ảnh/file public. Với triển khai công khai quy mô lớn, nên thêm giới hạn dung lượng, kiểm duyệt nội dung, xử lý upload an toàn và chính sách bản quyền.
