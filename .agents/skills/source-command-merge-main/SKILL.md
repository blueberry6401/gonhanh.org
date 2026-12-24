---
name: "source-command-merge-main"
description: "Migrated source command `merge-main`"
---

# source-command-merge-main

Use this skill when the user asks to run the migrated source command `merge-main`.

## Command Template

# Merge origin/main into current branch

Fetch và merge code mới nhất từ origin/main vào nhánh hiện tại, tự động resolve conflicts nếu có. Nếu nhánh hiện tại là `main` (track `fork/main`), sẽ phát hành bản mới lên fork sau khi merge thành công.

## Steps

1. **Fetch và merge từ origin/main**
   ```bash
   git fetch origin main --tags && git merge origin/main
   ```

2. **Nếu có conflicts:**
   - Đọc các file bị conflict (git sẽ báo trong output)
   - Phân tích conflict markers (`<<<<<<<`, `=======`, `>>>>>>>`)
   - Resolve bằng cách:
     - Giữ code từ cả 2 bên nếu cần thiết
     - Hoặc chọn 1 bên phù hợp
     - Xóa hết conflict markers

3. **Verify không còn conflict markers:**
   ```bash
   grep -r "<<<<<<" --include="*.rs" --include="*.swift" . || echo "No conflict markers"
   ```

4. **Commit merge (PHẢI commit trước khi publish để `git describe` lấy đúng version):**
   ```bash
   git add -A && git commit -m "Merge origin/main into $(git branch --show-current)"
   ```

5. **Phát hành bản mới lên fork (chỉ khi đang ở nhánh `main`):**
   ```bash
   make publish
   ```
   - Lệnh này tự chạy test, build, push `main` lên `fork`, tạo release trên `blueberry6401/gonhanh.org`, rồi mở lại app
   - Version là `<version upstream>.<n>`, ví dụ `1.0.166.1`; tag không có tiền tố `v` để không kích hoạt workflow release của upstream
   - App tự tải bản mới; bấm "Khởi động lại" trong app để cài
   - Chỉ push lên `fork`, không bao giờ push lên `origin`

## Notes

- Khi resolve conflicts, ưu tiên giữ cả 2 features nếu chúng không mâu thuẫn
- Giữ `UpdateChecker.releasesURL` trỏ về fork: nếu trỏ về upstream, bản upstream sẽ ghi đè các bản sửa riêng
- Nếu tests fail sau merge, đó có thể là issues đã có sẵn, không phải do merge
- Commit merge TRƯỚC khi publish để lấy đúng version từ origin/main
- Nếu xcodebuild lỗi plugin, chạy `xcodebuild -runFirstLaunch` trước
