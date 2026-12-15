# 音效授权说明

本目录下的 7 个 WAV 全部由本项目**自行合成**（见仓库根目录 `tools/gen_sfx.py` 的生成脚本，
用 numpy 做噪声整形、包络与和弦叠加），不包含任何第三方采样。

因此：

- **可以商用**、可以修改、可以再分发，无需署名；
- 作者放弃全部权利，等同 **CC0 / Public Domain**；
- 如果你之后想换成更真实的手感，可以直接用同名文件覆盖（`deal.wav` `play.wav`
  `shuffle.wav` `tick.wav` `timeout.wav` `win.wav` `lose.wav`），代码不用改。

## 想换成外部素材时的推荐（都是 CC0，可商用）

- Kenney · Casino Audio（洗牌 / 发牌 / 放牌 / 筹码）：<https://kenney.nl/assets/casino-audio>
- Kenney · UI Audio：<https://kenney.nl/assets/ui-audio>
- OpenGameArt（搜索 card / shuffle，注意逐个确认页面上的 License 字段）：
  <https://opengameart.org/art-search-advanced?keys=card+sound>

换成外部素材时请把对应的 LICENSE 文本一并放到本目录，CC-BY 类记得在游戏内或说明里署名。
