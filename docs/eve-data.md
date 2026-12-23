# 随包 EVE 物品数据

App 与主机都内置一份 EVE 物品数据，运行时不依赖物品图片 CDN 或在线名称接口。

## 生成内容

- `apps/mobile/assets/eve_data/catalog.json.gz`（约 4.8 MB，运行时解压约 29 MB）
  - 54,147 个 typeID 的中英文名称、groupId/categoryId、可选中英文描述（来自 `trnTranslations` 的 `invTypes/typeName` 与 `description`）。
  - 物品缩略图在 `thumbs.bin` 中的 `offset`、`length` 与类型（0 无图、1 官方 icon、2 render、3 blueprint）。
- `apps/mobile/assets/eve_data/thumbs.bin`（约 37 MB）
  - 20,424 张 WebP：已发布物品（排除无官方图片的 SKIN 分类）的 `icon?size=64`、舰船/无人机/建筑/太空舱等带 graphicID 类型的 `render?size=128`，以及蓝图 `bp?size=64`。
  - 已发布类型中仍有 31 个在官方图片服务返回 404/400 或无图，它们不打包图片；App 对其显示中性类别图标且不会再请求图片 CDN。
- `packages/eve_host/lib/src/type_names.g.dart`（约 1.25 MB）
  - gzip+base64 的中英文 type/group/category 名称表，供主机做中文搜索、英文精确分组/类别搜索、以及同步时物品英文名离线回退。

## 数据来源（生成时）

- SDE CSV：`https://www.fuzzwork.co.uk/dump/latest/csv/`（本次使用 2026-12-17 的 `invTypes.csv`、`invGroups.csv`、`invCategories.csv`、`trnTranslations.csv`）
- 官方图片：`https://images.evetech.net/types/{typeID}/icon|render|bp?size=...`

## 重新生成

1. 将上述 CSV 下载到同一目录（`invTypes.csv`、`invGroups.csv`、`invCategories.csv`、`trnTranslations.csv`；可选 `mapSolarSystems.csv` 等）。
2. 从 `trnTranslations.csv` 提取 tcID 6（类别名）、7（分组名）、8（物品名）、33（物品描述）的 `en`/`zh` 到 `loc_extract.json`。
3. 用官方图片接口下载缩略图并转为 WebP；缩略图命令参考提交记录中的 `/tmp/dl_thumbs.py`（排除 `SKINs` 分类，`Blueprint` 分类使用 `bp?size=64`，带 `graphicID` 的类型优先 `render?size=128`、失败回退 `icon?size=64`，其余使用 `icon?size=64`，并发不超过约 24，失败重试）。
4. 运行：

```bash
python3 tooling/eve_data/build_catalog.py \
  --sde /path/to/sde-csv \
  --thumbs /path/to/webp-cache \
  --repo .
```

脚本会生成 `catalog.json.gz`、`thumbs.bin` 与 `packages/eve_host/lib/src/type_names.g.dart`；把新资源一起提交后 CI 会将其打入 APK。

## 运行期读取

- `EveCatalog.load()` 在 `main()` 启动时解析 `catalog.json.gz` 到内存。
- 首次需要物品图时，把 `thumbs.bin` 从 Flutter asset 复制到应用支持目录（`eve_legion/eve_data/thumbs.bin`，校验总长度避免重复复制），之后按偏移打开文件读取单个 WebP；加载中显示骨架，复制/读取失败时显示可点重试按钮。
- 主界面与二级窗口统一用 `EveTypeIcon`：命中目录即显示随包图片；已知无图类型显示中性类别图标；仅目录中不存在的全新 typeID 才回退在线图片加载。
