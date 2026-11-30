# 部署到云服务器

游戏是纯静态前端，**服务器不需要 Node/Python/后端**，只要能发文件就行。

## 零、三步走

```powershell
# 1. 导出（在项目根目录，约 1 分钟）
pwsh -File tools/export_web.ps1        # 产出 release/web/ ，9 个文件 45 MB

# 2. 上传整个目录（index.html 是入口，所有文件必须在一起）
scp -r release/web/* root@你的服务器:/var/www/frogger/

# 3. 服务器上配 HTTPS 反代（见下面第一节），然后手机/电脑访问 https://你的域名/
```

在 GUI 里导出也可以：项目 → 导出 → 选 `Web` 预设 → 导出项目，路径就是 `release/web/index.html`。
导出预设已经调好了（见第三节），**不要**改回"VRAM 压缩"或"跨源隔离头"。

如果只是自己先看看效果，本地起一个静态服务器即可（Godot 的 web 版必须走 `localhost` 或 HTTPS，用局域网 IP 走 HTTP 会被浏览器判成非安全上下文而直接拒绝启动）：

```powershell
python -m http.server 8127 --directory release/web
# 浏览器打开 http://localhost:8127/
```

---

## 一、必须满足的三个条件

### 1. 必须 HTTPS（唯一的硬性阻塞）

Godot 4 的 Web 导出要求 [Secure Context](https://developer.mozilla.org/docs/Web/Security/Secure-Context)。
实测结果：

| 访问方式 | 结果 |
|---|---|
| `http://127.0.0.1:8127/` | ✅ 正常 |
| `http://localhost:8127/` | ✅ 正常 |
| `http://10.19.110.96:8126/`（局域网 IP） | ❌ `Secure Context - Check web server configuration (use HTTPS)` |

浏览器只把 `localhost` 和 HTTPS 视为安全上下文，**用 IP 走 HTTP 一定失败**。
所以线上必须是 HTTPS。三种做法：

- **Caddy**（最省事，自动申请证书）
  ```
  game.example.com {
      root * /var/www/frogger
      file_server
      encode zstd gzip
  }
  ```
- **Nginx + certbot**：`certbot --nginx -d game.example.com`
- **对象存储 / CDN**：Cloudflare Pages、Vercel、Netlify、阿里云 OSS、腾讯云 COS 都自带 HTTPS，直接传文件即可。

### 2. 正确 MIME 类型

`index.wasm` 必须以 `application/wasm` 返回，否则浏览器拒绝编译。
Nginx 若版本较老，在 `mime.types` 里确认有：

```
application/wasm  wasm;
```

现代 Nginx（1.21.1+）和所有主流云厂商默认已经正确。

### 3. 开启 gzip / brotli 压缩

这是体积问题，实测数据：

| 文件 | 原始 | gzip | brotli |
|---|---|---|---|
| `index.wasm` | 37.68 MB | 9.65 MB | **6.77 MB** |
| `index.pck` | 6.98 MB | 8.15 MB | 8.01 MB |
| `index.js` | 0.27 MB | 0.07 MB | 0.06 MB |

wasm 压缩率极高（26%），**不压缩的话首屏要下 45 MB**。
`index.pck` 本身已经是压缩格式，再压几乎没收益（97%），但也不会有害。

Nginx：

```nginx
gzip on;
gzip_types application/wasm application/javascript text/javascript text/css;
gzip_comp_level 6;
# 有 brotli 模块的话优先用 brotli，比 gzip 再小 30%
```

---

## 二、不需要的东西

**不需要 COOP/COEP 头。** 这两个头只有在线程版（`thread_support=true`）才需要。
本项目用的是单线程模板（`variant/thread_support=false`），实测在完全没有这两个头的
`python -m http.server` 上正常运行。

代价是单线程性能略低，但对这种 2D 像素游戏完全够用，换来的是部署简单得多
（不需要 `SharedArrayBuffer`，不需要处理各种 CDN 不转发这两个头的坑）。

---

## 三、导出预设里改了什么

`export_presets.cfg` 的 Web 预设（相对初始状态）：

| 项 | 原值 | 现值 | 原因 |
|---|---|---|---|
| `export_path` | `release/forggerWeb.html` | `release/web/index.html` | 静态主机默认找 `index.html`；路径也改成相对路径，换机器不用重设 |
| `variant/thread_support` | `false` | `false`（不变） | 单线程，免 COOP/COEP |
| `vram_texture_compression/for_desktop` | `true` | `false` | 像素画用有损纹理压缩会出脏边，关掉更安全 |
| `progressive_web_app/ensure_cross_origin_isolation_headers` | `true` | `false` | 不启用 PWA，这个选项只会造成误导 |
| `exclude_filter` | 空 | `addons/*,tests/*,tools/*,release/*` | 开发工具不进包，pck 8.76 → 6.98 MB |

---

## 四、部署前本地自测

```powershell
pwsh -File tools/export_web.ps1
cd release/web
python -m http.server 8000
# 浏览器打开 http://localhost:8000/
```

**只能用 `localhost` 测**，用局域网 IP 会看到 Secure Context 报错——那是正常的，
不代表部署有问题。

---

## 五、踩过的坑：中文全是豆腐块

第一次导出后浏览器里中文全是 `▯▯▯`，桌面版却正常。

原因：像素字体 `Better VCR`、`Crackman` 只含拉丁字形。桌面版 Godot 会回退到**系统字体**
（Windows/macOS 自带中文字体），而浏览器沙箱里**没有任何系统字体可用**，于是回退失败。

修法：把中文字形打包进游戏。

- `fonts/frogger_ui_cjk.otf`（21.8 KB）= Noto Sans SC 的子集，只含 UI 实际用到的 70 个汉字 + ASCII
- `scenes/ui/ui_font.gd` 在运行时把它挂成两个像素字体的 fallback，拉丁字母仍走像素字体，中文走子集
- `tools/subset_ui_font.ps1` 是生成脚本，**新增中文文案后必须重跑**，否则新字会变豆腐块

字体授权：Noto Sans SC 为 SIL Open Font License 1.1，见 `fonts/NOTO_LICENSE.txt`。

---

## 六、已知限制

- **存档在浏览器里**：`user://` 映射到 IndexedDB，清浏览器数据会丢最佳记录，且不同设备不共享。
- **首屏体积**：即使开 brotli 也有约 15 MB（wasm 6.8 + pck 8.0），首次加载视带宽需要几秒。之后靠 HTTP 缓存。
- **移动端已可玩（横屏）**：纯触摸设备上会自动出现左下角虚拟摇杆与右上角全屏键；
  竖屏时全屏压暗提示"请横屏游玩"并屏蔽输入，转到横屏后提示自动消失。
  - 摇杆是**四向吸附**（不是模拟量）：Frogger 是车道游戏，半斜推会让青蛙卡在两条车道之间。
  - 全屏键在进入全屏时会顺带调用 `screen.orientation.lock('landscape')`——浏览器只在这个
    用户手势内接受方向锁，所以手机上点一次全屏通常会自己转成横屏。
  - 桌面（无触摸点）上摇杆与提示都隐藏，键盘操作不受影响。
  - 需要重新生成字体子集的话别忘 `tools/subset_ui_font.ps1`（当前 70 个汉字）。

---

## 七、当前线上部署（g.cjj25.space）

服务器 `root@64.90.11.172`（Ubuntu 22.04 + Caddy v2.8.4），站点根目录 `/var/www/frogger`。

```powershell
# 1. 导出 + 生成预压缩 sidecar（index.wasm 39.5MB → 10.1MB）
pwsh -File tools/export_web.ps1

# 2. 上传到临时目录（用 scp -C，别用 pwsh 管道传二进制，会卡死）
scp -C -i C:\Users\Jiaji\.ssh\frogger_deploy_ed25519 `
    release\web\* root@64.90.11.172:/var/www/frogger_tmp/

# 3. 服务器上换版（先备份旧版本）
ssh -i C:\Users\Jiaji\.ssh\frogger_deploy_ed25519 root@64.90.11.172 `
    'rm -f /var/www/frogger_tmp/*.import; cp -a /var/www/frogger /var/www/_frogger_backup_$(date +%s); rm -f /var/www/frogger/*; mv -f /var/www/frogger_tmp/* /var/www/frogger/'
```

Caddy 站点块要点（`/etc/caddy/Caddyfile` 的 `g.cjj25.space:443`）：

| 文件 | 头 | 原因 |
|---|---|---|
| `/`、`index.html` | `Cache-Control: no-cache` | 入口页必须每次校验，换版本即时生效 |
| `index.wasm`、`index.js`、`*.png` | `public, max-age=86400` | 构建产物，命中缓存省流量 |
| `index.pck` | `no-cache` | 每次导出都会变；靠 ETag 304 校验，没变几乎不耗流量，变了立刻拿新包 |
| `index.wasm` | `Content-Type: application/wasm` | 类型不对 Godot 会拒绝启动 |

`file_server { precompressed gzip }` 会优先返回同目录的 `.gz` sidecar（wasm 只需传 10 MB 而不是 39.5 MB）。**换版时 `.gz` 必须和源文件一起更新**，否则浏览器会拿到旧压缩包——这是最容易漏的一步。

验证（从服务器本机绕开 Cloudflare）：

```bash
curl -sk --resolve g.cjj25.space:443:127.0.0.1 https://g.cjj25.space/ -D- -o /dev/null
```

