# SomeCar · 日湾环线

四辆赛车在 839 米的海湾公路上比赛三圈。发车后先穿过计时门，再依次通过两道分段门。每圈回到计时门时记录用时，最快圈保存在本机。提前刹车、选择干净的线路可以保住车速，撞碎木箱、塑料桶、矮砖墙或金属挡牌可以给氮气充能。第二圈要避开上一圈留下的残骸。

## 开始

Windows 版本只需运行 `build/windows/SomeCar.exe`。需要支持 Vulkan 计算着色器的 GPU。按 Enter 发车。

| 按键 | 操作 |
| --- | --- |
| W / ↑ | 加速 |
| S / ↓ | 刹车，停稳后倒车 |
| A、D / ←、→ | 左右转向 |
| 空格 | 手刹 |
| Shift | 加速时消耗氮气 |
| C | 切换追尾、远景和车内视角 |
| F | 切换驾驶辅助，默认开启弯前减速和轻微回正 |
| R | 车辆复位，保留场上破坏 |
| M | 静音或恢复 |
| Esc / P | 暂停、继续 |
| Backspace | 重新发车 |
| Q | 暂停或完赛后回到起点 |

## 工程和物理

这是一个独立的 Godot 4.7.2 工程，唯一的物理依赖是通过 Git 子模块固定的 [SomeVoxel](https://github.com/BiteTheDDDDt/SomeVoxel)。`somevoxel/godot/install-resident.ps1` 从结构模块入口解析资源依赖，生成本地插件。生成的插件和构建产物都不进入版本库。

- `game/track.gd` 管理闭环曲线、切线和里程。`game/race.gd` 管理发车、计时、排名、复位和镜头。
- `game/driver.gd` 定义赛车轮廓、四个车轮、面板材料、驾驶辅助和输入。`art/freight.gd` 定义 78 个可破坏物，共 713 个结构单元。渲染按求解结果更新，连接真正断裂后才计入破坏数。
- 引擎在 GPU 上按 720 Hz 固定步长推进玩家车辆、悬挂、接触、永久变形、断裂和碎片。实玩异步读取物理结果。快速转向、部分碎片的位置和赛果可随输入时机变化。
- 三辆电脑车使用沿赛道选线、按弯道限速和避让的简化模型。引擎的 CPU 平面接触接口计算玩家与护栏、对手的接触力和力矩，传给 GPU 积分。电脑车本身不参与整套体素破坏求解。车内视角为无遮挡的驾驶视角。
- `art/` 的车体、赛道、建筑和植被均由代码建模。`game/motor_audio.gd` 合成引擎、轮胎、破坏和发车音效。

## 从源码构建

在 Windows PowerShell 中执行以下命令，或用 `git clone --recurse-submodules` 获取已初始化子模块的项目。编辑器运行前先安装结构模块。

```powershell
git submodule update --init --recursive
./somevoxel/godot/install-resident.ps1 -Module Structure -Destination addons/somevoxel/gpu/resident
./build-windows.ps1 -Godot 'C:/Godot/Godot_v4.7.2-stable_win64.exe' -Template 'C:/Godot/templates/windows_release_x86_64.exe'
```

`build-windows.ps1` 接受 Godot 可执行文件及匹配的 Windows 导出模板路径。本工作区可直接使用默认路径。脚本从空目录重新安装模块，校验着色器导入，导出单文件 EXE，在独立桌面中完成三圈比赛，再校验 ZIP 的 SHA-256。测试过程中不会移动系统鼠标。日志及截图在 `build/verify` 下。

## 回归与录像

以下命令只让验证程序向车辆提供输入，物理结果和圈速均来自实际游戏。测试模式不修改个人记录。录像参数会写出 30 fps PNG 序列和同时间轴的 `audio.wav`。请选择已有的空目录。

```powershell
./build/windows/SomeCar.exe -- --race-test --captures=C:/Temp/race
./build/windows/SomeCar.exe -- --race-test --live --captures=C:/Temp/input
./build/windows/SomeCar.exe -- --race-test --film --captures=C:/Temp/movie
```

完整比赛验证三圈、有效赛果、沿途碰撞、氮气、暂停和重开。`--live` 通过 Godot 的输入事件走实时键盘与异步回读路径，验证变线、复位和残骸保留。`--film` 录制倒计时与开局 16 秒。
