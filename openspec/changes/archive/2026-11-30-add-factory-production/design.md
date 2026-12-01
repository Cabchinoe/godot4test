# 设计

- 使用 `InventorySaveData.warehouse_items` 持有所有实例；`factory_items` 保存格位与 UID，`factory_columns` 保存尺寸。旧存档默认 6×6、空棋盘。
- `FactoryContainer` 接入 `ItemLocation` 和现有原子转移；`FactoryService` 负责二合、包产出、棋盘扩建与索引修订。
- `conf/factory/merge_trees.json` 显式映射六条谱系的产物和包；`conf/items/supply_package.json` 注册包物品。
- 仅两个棋盘内的相同实例类型可合成；完好装备可以继续升级，破损装备、非空背包、已经开启的包不可合成。
- 资源包在棋盘内点击，按包等级权重选较低等级物资并放入最近空位；满格时不改变状态，耗尽时移除包实例。
- 每次成功交互保存；失败时展示状态。扩建重映射格位以保留行列坐标，任务触发尚未接入。
