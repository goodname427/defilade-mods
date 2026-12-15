# 抢先体验版模组

每个模组都在 `components/<包 ID>/` 下维护。用 `package.json` 声明版本、作者、目标游戏版本、Steam 构建号、资源包 SHA-256 和依赖，实际文件放在 `mods/<包 ID>/`。第三方许可和素材来源随包提供。

在仓库根目录运行 `python build_packages.py --out dist --offline-bundle`，生成管理器、各模组及 EA 合集。发布模组时上传对应 ZIP 和 JSON，并将 `dist/release-builds.md` 中对应的兼容与依赖声明放入 Release 正文。
