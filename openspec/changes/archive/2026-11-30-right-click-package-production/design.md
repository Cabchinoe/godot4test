# 设计

- 复用 `InventorySlot.item_right_clicked`，仅在生产区为资源包响应右键，立即选中并调用 `FactoryService.produce`。
- 左键单击只选中，左键双击仍转移物品；移除延迟计时器及待产出队列。
- 生产区操作提示和资源包提示文字说明右键产出。
