# 对局修改器扩展接口 v1

无需把修改器加入 `requires`。使用游戏进程内的 `Engine` 元数据发现接口。下面的示例在本模组玩法启用时添加一个操作。已有 `_process` 和 `_exit_tree` 时，将对应逻辑合入原方法。

```gdscript
const TRAINER := &"defilade_match_trainer_v1"
var trainer: RefCounted

func _process(_delta: float) -> void:
    var api: RefCounted = Engine.get_meta(TRAINER) if Engine.has_meta(TRAINER) else null
    if api != trainer:
        if trainer:
            trainer.unregister("my_mode", self)
        trainer = api
        if trainer:
            trainer.register("my_mode", self, "mode")

func _exit_tree() -> void:
    if trainer:
        trainer.unregister("my_mode", self)

func trainer_actions(game: Node) -> Dictionary:
    if not game.get("cfg").has_meta(&"my_mode"):
        return {}
    return {"bonus": ["奖励 +1", "match"]}

func trainer_apply(game: Node, key: String, _team: int, _seat: int) -> String:
    if key != "bonus" or not trainer_actions(game).has(key):
        return "当前玩法不可用"
    var cfg: Object = game.get("cfg")
    cfg.set_meta(&"my_bonus", int(cfg.get_meta(&"my_bonus", 0)) + 1)
    return "已增加奖励"
```

注册 ID 和操作 ID 使用 ASCII 标识符。注册成功返回 `true`。不同提供者可以使用同名操作。卸载时只可注销自己注册的 ID。

| 注册类型 | 显示规则 |
| --- | --- |
| `default` | 当前没有玩法提供专属操作时显示。内置 RTS 使用此类型。 |
| `mode` | 返回非空有效操作时替代默认项。多个启用的玩法提供者会合并。 |
| `extra` | 追加到当前列表。省略第三个参数时采用此类型。 |

`trainer_actions` 会被反复查询，执行前也会重新检查。应只读、快速，在不适用时返回空字典。每项为 `[按钮文字, 作用范围]`。

| 范围 | 回调次数 |
| --- | --- |
| `seat` | 每个选中的席位一次。可选方法 `trainer_shared(game, key, team)` 返回 true 时该队仅调用一次。 |
| `team` | 每支选中的队伍一次。 |
| `match` | 整局一次，传入一个选中的队伍和席位。适合玩法自行统一分发奖励。 |

默认按游戏实际队伍和席位生成选择器。玩法可实现 `trainer_seats(game) -> Array`，返回可选的 `Vector2i(队伍, 席位)` 列表，编号从 0 开始。未指定范围时由游戏席位决定。修改器会在执行前重新核对所有目标，拒绝失效席位，并按范围去重。

联机时所有玩家需使用同版修改器并同意，只有房主执行。提供者负责通过游戏或玩法已有的同步机制传递效果。操作应立即返回状态文字，暂停时也能执行。单人分进程模拟时，窗口和模拟进程都要注册相同的操作 ID。窗口只传递操作 ID 和目标席位，模拟进程重新验证并执行。
