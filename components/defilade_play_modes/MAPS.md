# 玩法选图

玩法提供者可按玩法编号实现 `map_policy(option: int) -> Dictionary`。不实现或返回空字典时，沿用原版选图。

```gdscript
func map_policy(option: int) -> Dictionary:
    if option == 1:
        return {"allow": [11, 15], "default_map": 15,
                "sizes": {15: [1, 3]}, "default_size": 1}
    return {"deny": [11]}
```

地图编号使用原版单人菜单的 `map_idx`。框架负责转换 Steam 房间编号，选项始终受当前入口可用地图限制。

| 字段 | 含义 |
| --- | --- |
| `allow`、`deny` | 允许或排除的地图编号数组。排除优先，省略 `allow` 时保留其余可选地图。 |
| `sizes` | 按地图编号指定可选尺寸。生成器 11 使用 0–2，村庄 15 使用 1–4。 |
| `default_map`、`default_size` | 初选地图与尺寸，仍须满足筛选条件。 |
| `gen_code` 或 `gen_codes` | 固定一个原版生成码，或通过“新地图”轮换多个预设。使用可由原版 MapGen 读回的完整码。 |
| `gen_labels`、`gen_descriptions` | 按生成码提供标题和说明。提供说明时隐藏该预设不可编辑的生成参数。 |

需要自定义地形时，可用生成码作为预设标识，并实现 `map_preview(option: int, code: String) -> Texture2D` 提供对应预览。三种入口应复用同一份生成配置。

- 单人从 `launch_solo` 的 `menu.gen_code` 读取选择。
- 直连由房主调用 `room.configure_match_map(cfg, 2)`，成功后读取 `cfg.mapgen`。
- Steam 房主可实现 `configure_lobby_map(cfg: RefCounted, code: String) -> void`，在原版建图前修改配置。地图变化后，队友需重新确认。

将地形参数和种子写进原版同步的配置字段。自定义地形使用的生成码只在该玩法内标识相同布局。参考 [僵尸求生的预设](../defilade_zombie_survival/mods/defilade_zombie_survival/defense_map.gd) 和 [选图测试](../../tests/ModeMaps.gd)。
