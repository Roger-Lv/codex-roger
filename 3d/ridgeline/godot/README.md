# CC 与 Roger · 奔跑、急停与回望

在 Godot 4.6.3 中导入本目录的 `project.godot`，按 **F5** 运行。macOS 可双击 `播放演出.command`。首次启动会导入两位角色和场景贴图。此工程完整包含这段演出所需的数据。

## 演出与控制

两人以最高 2.60 m/s 并排跑进镜头。CC 在 4.15 秒开始制动，Roger 比她晚 0.17 秒。CC 转 126°，Roger 转 120°。7.36 秒切 CC，9.95 秒切 Roger，12.67 秒回双人镜头。影片总长 14 秒。

| 按键 | 功能 |
| --- | --- |
| 空格、R | 暂停或继续、从头重播 |
| 0 | 恢复剪辑镜头 |
| 1、2、3、4、5 | 跟跑、急停转身、CC 脸、Roger 脸、两人半身 |
| C、H | 开关身体碰撞、显示接触修正热区 |
| F2、Tab | 进入或退出表情检查；切换角色 |
| ←、→、↑、↓ | 切换控制、以 0.1 为步长调节强度 |

## 表情与造型

每人 71 个不同名称的形变和视线控制，以及 AU45 双眼眨眼与左右 AU46 单眼眨眼三个时间控制。设定含两组组合校正。编号和动作含义在 `actions.json`，口、眼睑、面颊、舌与颈部使用各自的网格。交互试镜给时序控制周期性注入脉冲；批量逐项截图显示峰值。单项输出照片和中性脸逐像素的差异记录在 `checks/facs-render-test.json`。角色沿用各自仓库的半写实设定。

## 动作数据与动态

`run.json` 存有 30 Hz 的根位移、身体关节、足部目标、支撑标志和面部权重。运行时插值并在支撑阶段对踝部再做二节 IK。弹簧以最高约 1/120 秒的子步长跟随速度、加速度与转向。25 个骨架胶囊分担头颈、肩、上臂、腰髋、大腿和前臂接触。胶囊端点、半径、采样顶点和蒙皮权重位于 `contact.json`。

导向骨与胶囊先发生接触；`contact.gdshader` 再对蒙皮后的顶点修正位置，UV2.x 保存自由端权重。开启 H 时，产生修正的区域呈橙色。CPU 在相同时间、姿势和碰撞体上按相同距离模型复算 201,600 次。原始记录在 `checks/contacts-on.json` 与 `checks/contacts-off.json`。胶囊之间的接触测试覆盖本段演出；发束互撞、布料自碰撞及真实身体三角面的全表面穿插检查尚未覆盖。

项目同时提供 Blender 5.2.3 源工程。在对象模式选择 CC 或 Roger 的骨架，从自定义属性编辑面部。时间轴 1–421 帧含首尾姿态和五个相机标记。身体与导向骨有关键帧，几何节点位于 Armature 之后，预览三轮胶囊投射。实时支撑腿 IK 和重叠胶囊的残余修正使用 Godot 实现；影片以游戏工程为准。

## 复测

从 `project.godot` 同目录运行。以下为 macOS Metal 命令。可把 `godot` 替换为本机引擎绝对路径。

```sh
godot --headless --editor --path . --import
mkdir -p test-output/faces test-output/studio
godot --path . --rendering-driver metal --write-movie "$PWD/test-output/run.avi" --fixed-fps 30 --quit-after 420 -- --capture --audit="$PWD/test-output/on.json"
godot --path . --rendering-driver metal --fixed-fps 30 --quit-after 425 -- --capture --free --audit="$PWD/test-output/off.json"
godot --path . --rendering-driver metal --fixed-fps 30 -- --faces="$PWD/test-output/faces"
godot --path . --rendering-driver metal res://Review.tscn -- --review="$PWD/test-output/studio" --old="$PWD/checks/reference-atlases"
godot --path . --rendering-driver metal --disable-vsync --max-fps 0 -- --bench="$PWD/test-output/bench.json"
godot --path . --rendering-driver metal --disable-vsync --max-fps 0 -- --baseline-lod --bench="$PWD/test-output/bench-base.json"
```

要复录碰撞对照，用 `--write-movie` 分别录 220 帧，用户参数选择 `--capture --proof --highlight` 与 `--capture --proof --free`，镜头在第 4 秒切换角色。同一时刻的动力学均保持开启。逐项表情、三档握拳与正侧背审查使用同一套引擎资产；`Review.tscn` 会将固定工作灯和正交视角下的检查图输出至传入的目录。

## 资源

原画来自 [CC](https://github.com/Roger-Lv/codex-cc) 与 [Roger](https://github.com/Roger-Lv/codex-roger)。服装与装备的 13 条品牌链接和差异记录在 `checks/wardrobe.json`。场景采用 Poly Haven 的 [Alps Field HDRI](https://polyhaven.com/a/alps_field) 与 [Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock) 地表。
