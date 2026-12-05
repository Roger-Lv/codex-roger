# CC 与 Roger · 山间相遇

一段 14 秒的双人实时演出。CC 转身挥手，Roger 看向她并点头回应。开场的全身镜头可以检查两套着装，之后的近景可以检查眼皮闭合、嘴角、视线与头发轮廓。

## 播放

在 Godot 4.6.3 中导入同目录的 `project.godot`，打开后按 F6 运行 Overlook 场景，或按 F5 运行整个项目。macOS 已安装 Godot 时，也可以双击 `播放演出.command`。工程包含角色网格、皮肤与衣着贴图、场景和演出数据，初次打开需要等待引擎导入资源。

| 按键 | 操作 |
| --- | --- |
| 空格 / R | 暂停、继续 / 从头播放 |
| 0 / 1 | 剪辑镜头 / 双人中景 |
| 2 / 3 | CC / Roger 面部近景 |
| 4 / 5 | CC 肩前发束 / Roger 冲锋衣下摆 |
| D / W | 切换发束与衣摆动态 / 切换风力 |

## 角色控制

每人有 16 个不同的面部控制。左右两侧分别控制眨眼、扬眉、皱眉、提颊和嘴角，另外有四个视线方向、张口和圆唇。上下眼皮与睫毛跟随眨眼，下颌带动下唇，唇间有独立口腔表面。两人保持各自的原画比例，肌肤使用独立的 2048 × 1024 色彩图、微法线和粗糙度，眼睛保留原设虹膜与眼线。CC 的肩前发束和 Roger 的帽沿碎发由贴有纵向纤维纹理的几何发片补充。

CC 有 42 根骨骼，其中 9 根驱动头发，4 根驱动衬衫下摆，10 根控制手指。Roger 有 29 根骨骼，其中 6 根驱动帽沿短发，4 根驱动冲锋衣下摆。开口以上的布料逐渐减小动态骨骼权重。引擎按最多约 1/120 秒的子步长积分阻尼弹簧，输入包括风和头部转速。Blender 的对应动作已写入时间轴，Godot 播放时独立求解动态。

`performance.json` 保存两人的关节角度和表情权重。引擎按时间插值，在角色自己的骨骼坐标系内播放。编辑 Blender 源文件时，选择角色骨架，在自定义属性中可以单独预览面部通道。源文件以每秒 30 帧编排，第 1 至 421 帧涵盖起止姿势，五个相机标记对应剪辑切点。

## 复测

以下命令从本工程目录运行。初次导入完成后再录制。Metal 驱动适用于 macOS。项目也可以在其他平台打开，本次性能数据来自 Mac。

```sh
godot --headless --editor --path . --import
godot --path . --rendering-driver metal --write-movie /tmp/cc-roger.avi --fixed-fps 30 --quit-after 420
godot --path . --rendering-driver metal --disable-vsync --max-fps 0 -- --benchmark=/tmp/fieldlight-1080.json
godot --path . --rendering-driver metal --disable-vsync --max-fps 0 -- --720p --benchmark=/tmp/fieldlight-720.json
```

对照镜头锁定身体与表情，保持同一风场和摄影机。下列两次渲染分别可见发束与衣摆运动、以及冻结后的基线。

```sh
godot --path . --rendering-driver metal --write-movie /tmp/active.avi --fixed-fps 30 --quit-after 180 -- --study
godot --path . --rendering-driver metal --write-movie /tmp/frozen.avi --fixed-fps 30 --quit-after 180 -- --study --no-secondary
```

## 素材来源

角色沿用作者发布的造型。产品核验记录列出商品页、配色、货号，以及原画与具体实物之间的差异。[CC 原设](https://github.com/Roger-Lv/codex-cc) · [Roger 原设](https://github.com/Roger-Lv/codex-roger)

场景远景与天空基于 Andreas Mischok 的 Alps Field，近景地表使用 Rob Tuytel 的 Aerial Grass Rock。两份摄影素材均由 Poly Haven 以 CC0 发布。[Alps Field](https://polyhaven.com/a/alps_field) · [Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock)
