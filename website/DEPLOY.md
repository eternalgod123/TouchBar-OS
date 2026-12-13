# TouchBar OS 独立官网部署指南

`website/` 目录为 **零外部依赖纯静态站点**（无第三方 CDN 字体/脚本阻塞，国内服务器毫秒直出），可直接部署到你的任意 Linux / Nginx / Caddy / 对象存储服务器。

## 1. 部署前快速替换你的链接（5 秒）
打开 `website/index.html` 底部 `<script>` 里的 `SITE_CONFIG`，替换为你自己的地址：
- `githubUrl`: 你的 GitHub 仓库地址
- `afdianUrl`: 你的爱发电 / 赞助二维码页地址
- `downloadUrl`: 默认为 `./downloads/TouchBar-OS-2.1.dmg`（同服务器直链下载）

## 2. 将最终 DMG 放入下载目录并上传到服务器
```bash
# 把打包好的 DMG 复制进 website/downloads/
cp dist/TouchBar-OS-2.1.dmg website/downloads/

# 通过 rsync / scp 一键上传到你的服务器（替换 user@your-server-ip）
rsync -avz --progress website/ user@your-server-ip:/var/www/touchbar-os/
```

## 3. Nginx 最小配置示例
```nginx
server {
    listen 80;
    server_name touchbar.yourdomain.com;
    root /var/www/touchbar-os;
    index index.html;

    location /downloads/ {
        add_header Content-Disposition "attachment";
        expires 7d;
    }

    location /assets/ {
        expires 30d;
    }
}
```
重载 Nginx (`sudo nginx -t && sudo systemctl reload nginx`) 即可上线。
