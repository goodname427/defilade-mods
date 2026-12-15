# 抢先体验版模组

每个模组都在 `components/<包 ID>/` 下维护。用 `package.json` 声明版本、作者、目标游戏版本、Steam 构建号、资源包 SHA-256 和依赖，实际文件放在 `mods/<包 ID>/`。第三方许可和素材来源随包提供。

在仓库根目录运行 `python build_packages.py --out dist --offline-bundle`，生成管理器、各模组及 EA 合集。发布模组时上传对应 ZIP 和 JSON，并将 `dist/release-builds.md` 中对应的兼容与依赖声明放入 Release 正文。

## 游戏兼容性

在每个包的 `metadata` 中填写 `game_app_id` 和 `game_versions`。抢先体验版使用 Steam App ID `5246700`。版本按三段数字比较，以下写法的空格不可省略。

| game_versions | 适用版本 |
| --- | --- |
| `0.1.238` | 仅 0.1.238 |
| `0.1.238 || 0.1.240` | 仅列出的两个版本 |
| `>=0.1.238 <=0.1.240` | 包含两端 |
| `>=0.1.238 <0.2.0` | 从 0.1.238 起，到 0.2.0 之前 |
| `*` | 同一发行版的全部可识别版本 |

`game_version`、`steam_build_id` 和 `game_sha256` 记录打包核对的基准版本。打包工具根据兼容声明生成启动检查、发布说明、描述文件和旧管理器可识别的文件指纹。新增小版本处于声明范围内时，游戏内管理器可直接识别。未声明版本范围的历史包沿用精确指纹校验。

## 玩法的对局设置

每个玩法用 `match_rows(option, cooperative, draft, editable)` 返回字段名到原版控件的字典。`match_policy(option)` 决定这些控件如何排列，单人、直连和 Steam 共用。房客可切换分组查看，只有房主能修改共享规则。

```gdscript
func match_policy(_option: int) -> Dictionary:
    return {
        "inline": ["duration", "prep", "waves", "horde"],
        "sections": {"开局资源": ["starting_supply", "starting_ammo"]},
        "more": "更多规则"
    }
```

- 默认保留游戏的原有设置和顺序。单人及直连用 `solo_hide` 省略不适用的敌方、AI 或观战行。Steam 用 `lobby_hide` 和 `lobby_labels` 按原版行标识隐藏或改名，`layout` 声明固定席位规模。
- `inline` 指定一级页顺序。`sections` 指定二级分组和顺序。字段只放一次，一级优先。未列出的字段追加到一级页。省略 `sections` 可全部平铺，分组没有内容时不会生成入口。
- 单人和直连的 `presets` 行占用原版「模式」位置。Steam 沿用房间的「模式」行。玩法预设只修改自身规则，避免重置阵营、迷雾或地图。
- 分组值也可用字典按种类细分。切换分组只影响本地界面，联机同步使用稳定的字段顺序，独立于显示顺序。
