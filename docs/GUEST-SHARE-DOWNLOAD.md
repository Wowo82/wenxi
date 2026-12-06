# 夸克 / UC / 移动分享游客下载

2026-12-06 修复。目标是把 [pan-downloader](https://github.com/Wowo82/pan-downloader) 已验证的游客链路移植到客户端，让未登录用户也能直接下载分享文件，并补齐移动云盘的视频播放。

## 夸克 / UC：直链接口选错入口

两个网盘共用阿里云盘内核，`POST /1/clouddrive/share/sharepage/token` 和 `share/sharepage/detail` 游客一直可用，列表与子目录没有变化。问题出在取直链的 `file/download`：

| 入口参数 | 游客结果 |
| --- | --- |
| `pr=ucpro/UCBrowser&fr=pc`（原实现） | HTTP 401 / `code=31001`，`require login [pc web guest only allows single image]` |
| `pr=ucpro/UCBrowser&fr=wechat` | HTTP 200，返回原文件 `download_url` 与正确 `size` |

`fr=pc` 的网页游客只放行单张图片，所以原实现只能提示“登录”或“超过 50 MB 需登录”。`fr=wechat` 是微信小程序入口，游客可下载视频、压缩包、APK、文档等全部类型，没有 50 MB 限制。

实现要点（`lib/data/providers/cookie_cloud.dart`）：

- 只有游览器会话（`_sessions.current.owner == null`）改用 `fr=wechat`；已登录账号仍走 `fr=pc` + Cookie，不改变账号直链与转存路线。
- 游客请求不带 Cookie，只带 `Origin` / `Referer`；直链探测和下载使用客户端 UA，夸克直链可省略 `Referer`，UC 保留 `https://drive.uc.cn/`。
- 直链仍校验 `fid`、文件大小、`Content-Range` 与域名（`.quark.cn` / `.uc.cn`），失败时沿用原有的刷新分享凭证、账号直链、临时转存兜底。

## 移动云盘：目录免费、视频免登录

`getOutLinkInfoV6` 游客可完整列目录（AES-128-CBC 加密，密钥与网页一致）。文件项中的 `presentURL`：

- 视频：返回 `https://*.mcloud.139.com/v3/hls/.../playlist.m3u8?...`，是服务端 720p 转码的 HLS 流，无需登录。
- 非视频（APK / ZIP / 文档）：恒为空；`dlFromOutLinkV3` 取原文件仍要求登录（`200000401`）。

现在分享页在未登录时：

- 视频可以直接播放或下载。下载前按目录重新读取一次 `presentURL`（有效期约 8 小时，不写入文件列表缓存），按 HLS 分片合并，保存为 `.ts`；这是转码流，不是原片，清晰度以服务端为准，因此任务总大小显示为未知。
- 其它文件抛出可操作的登录提示：登录移动云盘后转存再下载。
- 口令分享仍需要登录；已登录用户的转存下载路线不变。

实现位置：`lib/data/providers/c139.dart` 的 `_guestShareDownload` / `_sharePresentUrl`。

## 实测

外网直连，未使用账号 Cookie：

| 平台 | 分享 | 结果 |
| --- | --- | --- |
| 夸克 | `030dec6dafc8`，220 个文件 | 62 MB / 197 MB / 335 MB 视频、14 MB ZIP、1.6 MB RAR 均取到直链，`Range` 探测 206 且长度一致 |
| UC | `2e678fc09e064`，195 个文件 | 118 MB RAR 取到直链并探测 206；`fr=pc` 同请求返回 31001 |
| 移动 | `2yA8ywQ6cho0g` | 两个 MP4 返回 720p `playlist.m3u8`，二级清单无加密、分片可取 |
| 移动 | `2s2xSSz1jHal1` | 82 个 APK 的 `presentURL` 全为空，按登录提示处理 |

## 回归

- `test/quark_share_download_test.dart`：夸克与 UC 游客使用 `fr=wechat`、无 Cookie、100 MB 文件直接成功；账号路线与转存路线保持原断言。
- `test/c139_share_guest_test.dart`：移动游客视频返回 HLS 地址、大小未知；非视频提示登录。
- `test/uc_original_download_test.dart`、`test/cookie_cloud_integrity_test.dart`、`test/download_preparation_test.dart` 等下载与完整性用例通过。
