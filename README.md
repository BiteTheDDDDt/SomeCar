# SomeCar

SomeCar 是一款单人街机赛车游戏。你将驾驶 27 号赛车，与三名电脑车手争夺三圈比赛的冠军。穿过沙丘、冲下跳台、撞开路障后，车损和散落在赛道上的碎片都会留到下一圈。

**[下载 Windows x64 版 v0.5.2](https://github.com/BiteTheDDDDt/SomeCar/releases/download/v0.5.2/SomeCar-0.5.2-windows-x64.zip)**　·　[最新发行版与校验文件](https://github.com/BiteTheDDDDt/SomeCar/releases/latest)　·　[开发与物理模拟](docs/DEVELOPMENT.md)

主干 `main` 的 **v0.8.0** 提供两种车型、四条赛道和三阶漂移喷射。附近的对手也会扬沙、推水并受阻减速。公开下载的 **v0.5.2** 包含原版赛车和前三条赛道。体验新内容请[从源码运行](#从源码运行)。

![飞瀑天路实机画面。27 号赛车穿过瀑布下的浅滩，撞飞的路桶和水花掠过车头。](docs/screenshots/sky-falls.jpg)

## 快速开始

需要 **Windows x64** 和支持 **Vulkan 计算着色器** 的显卡。下载发行版中的 `SomeCar-0.5.2-windows-x64.zip`，解压后运行 `SomeCar.exe`。游戏自带运行时，无需安装 Godot。

1. 按 `1`、`2`、`3`、`4` 选赛道，按 `Q` / `E` 选车，按 `Tab` 切换休闲、竞速或专家难度。v0.5.2 可选 `1` 至 `3`。
2. 按 `Enter` 进入比赛。倒计时结束后按住 `W` 加速，用 `A` 和 `D` 转向。
3. 每圈依次通过两个分段门，再穿过终点线。每种车型、每条赛道分别保存个人最快圈速。

## 选择赛车

| 疾风 GT | 荒原 4×4 |
| --- | --- |
| ![疾风 GT 在日湾环线发车](art/lineup0.png) | ![荒原 4×4 在赤沙峡谷发车](art/truck1.png) |
| 1,240 kg，车身低，铺装路面加速快，适合连弯和漂移。 | 1,680 kg，轮胎直径 1.05 米，底盘高、悬挂行程长，适合松沙和浅滩。 |

按 `Q` / `E` 或点击车型卡片切换。每次从菜单进入比赛，三名对手会随机搭配两种车。`Backspace` 重开保留当场阵容。

## 四条赛道

| [日湾环线 · Porto Sole](docs/screenshots/coast.jpg) | [赤沙峡谷 · Oasis Rally](docs/screenshots/oasis.jpg) | [飞瀑天路 · Sky Falls](docs/screenshots/sky.jpg) |
| :--- | :--- | :--- |
| ![日湾环线首弯，赛车侧滑并拖出胎烟](docs/screenshots/coast.jpg) | ![赤沙峡谷，三辆赛车并排穿过水沟](docs/screenshots/oasis.jpg) | ![飞瀑天路，红色赛车从跳台飞越山谷](docs/screenshots/sky.jpg) |
| **839 米** · 沿海公路。首弯适合练习漂移，出弯时留意路面上的薄沙。 | **829 米** · 越野赛道。连续沙垄之间有四道水沟和三座短跳台。 | **1,270 米** · 山谷赛道。四座高跳台连接长直道，首跳之后就是瀑布浅滩。 |

### 第四关 · 潮汐沙海 · Dune Tide

**379 米** · 全程铺满松沙。四座沙丘从平坦的基底到坡顶都由可移动的沙粒堆成，三片宽浅滩的水下也铺着沙。起步后顺着长坡加速，越过第一道沙脊，入水前先把车头摆正。

![潮汐沙海实机画面，27 号赛车在第一片浅滩冲起水花，左右两侧各有一辆对手车](art/lineup3.png)

沙粒和水粒按区域保存在显存中。游戏根据车速和行驶方向提前激活前方的区域，GPU 实时模拟轮胎推沙和涉水时的接触。赛车驶离后，区域进入休眠，保留沙水的分布，下一圈再经过时继续模拟。

## 驾驶与破坏

**手动漂移**　试试日湾环线的第一个右弯。车速超过约 29 km/h、前后轮都接地时，按住 `W`，同时按 `D` 和空格起漂。甩尾后保持油门和空格，想减小角度就松开 `D` 或轻点 `A` 反打。漂移时前轮方向由你控制。

**出弯喷射**　看屏幕下方的蓄力条，听蓄力提示音。蓝、绿、金三档分别提供 **0.77、1.08、1.39 秒**的喷射。至少充满一档后，保持 `W`，对准出口松开空格就能喷射。松油或踩刹车会中断喷射。漂移还能补充氮气，即使氮气已满也能喷射。

| [入弯 · 极限漂移](docs/screenshots/drift-1.jpg) | [出弯 · 极限喷射](docs/screenshots/drift-2.jpg) |
| --- | --- |
| ![疾风 GT 在车群中侧滑，三段蓄力条全部亮起](docs/screenshots/drift-1.jpg) | ![同一次漂移滑行 62 米后松开空格，双侧尾焰喷出，升至第一名](docs/screenshots/drift-2.jpg) |

**选择路线**　每条赛道有 78 个可破坏物。撞碎木箱、塑料桶、矮砖墙或金属挡牌可以补充氮气，但车头受损会影响转向和动力。车门、引擎盖、GT 的尾翼和皮卡的备胎等部件都可能脱落。复位会把车送回赛道，保留车损和现场的残骸。

**观察物理效果**　按 `F3` 查看车体质量、永久变形、四轮载荷和沙水粒子的接触数据。玩家车辆和附近的沙粒、水粒在 GPU 上交换冲量。右侧可以对照三名对手的车型、时速、沙水减速和水深。

## 键盘操作

| 按键 | 功能 |
| --- | --- |
| `Q` / `E` | 选关时切换车型 |
| `W` / `↑` · `S` / `↓` | 加速 · 刹车，停稳后倒车 |
| `A` / `←` · `D` / `→` | 左转 · 右转 |
| `空格` · `Shift` | 按住漂移，保持油门并松开空格喷射 · 手动氮气加速 |
| `C` · `B` · `V` | 切换追尾、远景和车内镜头 · 侧拍 · 车头视角 |
| `F` · `F3` | 切换普通行驶时的防甩尾辅助（默认关闭） · 显示物理数据 |
| `R` · `Backspace` | 车辆复位 · 重新发车 |
| `Esc` / `P` · `Q` | 暂停或继续 · 暂停或完赛后返回选关 |
| `M` | 切换静音 |

## 从源码运行

项目使用 Godot **4.7.2** 和 [SomeVoxel](https://github.com/BiteTheDDDDt/SomeVoxel)。请用 Git 递归克隆仓库。GitHub 自动生成的源码压缩包不含引擎子模块和验证脚本需要的 Git 索引。

在 Windows PowerShell 中执行以下命令。

```powershell
git clone --recurse-submodules https://github.com/BiteTheDDDDt/SomeCar.git
Set-Location SomeCar
./somevoxel/godot/install-resident.ps1 -Module Regions -Destination (Join-Path (Get-Location).Path 'addons/somevoxel/gpu/resident')
./tests/verify-boundary.ps1
```

用 Godot 打开 `project.godot`，等待资源导入完成，按 `F5` 运行。Windows 导出、物理实现、回归测试和实机录像流程见[开发文档](docs/DEVELOPMENT.md)。现有的单圈实录和 `record-laps.ps1` 录制脚本覆盖前三条赛道。

## 致谢

SomeCar 使用 [Godot Engine](https://godotengine.org/) 运行，由 [SomeVoxel](https://github.com/BiteTheDDDDt/SomeVoxel) 提供材料与结构求解。车体、赛道和场景由代码建模，发动机、轮胎和碰撞音效在运行时合成。

[Godot 与第三方组件版权及许可声明](docs/THIRD-PARTY-NOTICES.txt)
