# SomeCar 开发指南

[返回首页](../README.md) · [构建 Windows 版本](#从源码构建) · [录制单圈](#三关单圈录像) · [运行测试](#回归与短片)

## 工程和物理

SomeCar 是一个独立的 Godot 4.7.2 工程，唯一的物理依赖是通过 Git 子模块固定的 [SomeVoxel](https://github.com/BiteTheDDDDt/SomeVoxel)。`somevoxel/godot/install-resident.ps1` 从 Regions 入口递归解析脚本和着色器依赖，生成本地插件。生成的插件和构建产物都不进入版本库。

- `game/track.gd` 管理闭环曲线、切线和里程。`game/race.gd` 管理发车、计时、排名、复位和镜头。
- `game/driver.gd` 定义赛车轮廓、四个车轮、面板材料、驾驶辅助和输入。`art/freight.gd` 定义 78 个可破坏物，共 874 个结构单元。渲染按求解结果更新，连接真正断裂后才计入破坏数。
- 引擎在 GPU 上按 720 Hz 固定步长推进玩家车辆、悬挂、接触、永久变形、断裂和碎片。实玩异步读取物理结果。快速转向、部分碎片的位置和赛果可随输入时机变化。
- 三辆电脑车使用沿赛道选线、按弯道限速和避让的简化模型。引擎的 CPU 平面接触接口计算玩家与护栏、对手的接触力和力矩，传给 GPU 积分。电脑车本身不参与整套体素破坏求解。车内视角为无遮挡的驾驶视角。
- `art/` 的车体、赛道、建筑和植被均由代码建模。`game/motor_audio.gd` 合成引擎、轮胎、破坏和发车音效。

### 引擎与游戏的边界

| 职责 | 归属 |
| --- | --- |
| 颗粒占格、沙水运动与回收、物体接触和冲量、结构断裂、渲染及状态回读 | SomeVoxel 的 Regions 和 Structure 模块 |
| 赛道和地表采样输入、沙水的初始布局、瀑布出口和激活范围 | SomeCar 的关卡脚本 |
| 驾驶输入、漂移辅助、动力参数、护栏与对手接触请求、氮气、损伤规则 | SomeCar 的驾驶与比赛脚本 |
| 选线和简化的电脑车运动、镜头、计时、声音、美术和录制 | SomeCar |

`game/race_world.gd` 将激活区间、轮胎控制和受力信息传给 `regions.gd`。游戏读取返回的姿态、载荷和破坏状态。复位使用公开的 `place_compound` 接口。完整 World 的角色交互、形态和全局编辑功能没有进入本游戏的插件。

`tests/verify-boundary.ps1` 检查子模块版本、本地插件文件和着色器引用哈希，拒绝多余的引擎文件、游戏资源反向引用、直接访问私有 GPU 工作对象和常见的快照写入。Windows 导出前会对干净的暂存目录执行相同检查。脚本是针对已知违规方式的静态检查，运行时的休眠区隔离和双向作用另由 SomeVoxel 回归测试覆盖。

### 操控与漂移

键盘转向随车速限制最大舵角，短按时逐渐打入，回正和反打更快。油门逐步建立，脚刹停稳后继续按住 S 才会倒车。六个前进挡按纵向速度升降挡，发动机声音跟随转速。速度越高，弯前提示看得越远。车速表使用物理模拟的水平速度。

默认追尾镜头随车速逐渐拉远、降低和拓宽视野，在侧滑时朝车辆的实际移动方向偏转。高速或使用氮气时，画面边缘有轻微的运动模糊。C 可切到高位或车内视角。

起漂时，后轮先短暂抱死。约 0.16 秒后制动开始释放，继续踩油门会让后轮带动力空转。SomeVoxel 在 GPU 上按胎面与地面的相对速度、载荷和驱动力求解纵横向摩擦，轮胎与沙水交换冲量时也使用同一胎面速度。转向控制器根据侧滑角和偏航角速度调整前轮。公路胎烟、轮迹和漂移表是游戏层反馈。

短暂反打会让后轮恢复抓地，回到原方向后可以接着漂。持续反打约 0.24 秒会结束当前方向的漂移，保持反方向和空格时可以转入另一侧。侧滑过大时逐步降低后轮空转，完全失控、擦碰护栏或长时间腾空会结束这次漂移。只要仍按住空格和方向，恢复稳定接地和足够车速后就能再次起漂。四轮离地不计漂移距离。

### 车损和颗粒

玩家车前端有 7 × 3 个塑性变形节点。左右前包围、引擎盖、两扇车门、左右后包围和尾翼独立累计局部撞击功。固定点达到极限后，求解器从车体扣除相应质量，施加反冲，分别推进零件的平移和旋转。变形、掉漆和玻璃裂纹由材质读取物理状态后显示。前部伤损影响转向和动力，车门与尾翼破损增加阻力。车体的主要碰撞体仍是截面挤出形状，脱落件用包围盒碰撞。

四关统一通过 SomeVoxel 的 `Regions` 接口运行。每个 120 Hz 的材料步内，底盘、滚动支撑、脱落件和刚性障碍物与沙粒、水粒在 GPU 上交换冲量。随后引擎执行 6 个 720 Hz 刚体子步。越野关的地面高度、抓地和软基层下陷来自连续地形采样。薄尘与雾气由游戏绘制，飞沙和水粒由引擎直接绘制。第二、三关额外绘制轮迹，第四关的车辙由推开的沙粒形成。

- `game/coastal_grid.gd` 在公路铺设 148,404 颗沙粒，网格间距 25 mm。最薄处横过行车线，较高的沙脊靠近路肩。
- `game/race_grid.gd` 在 8 片沙垄和 4 道水沟中铺设 25 mm 网格，初始化 2,760,000 颗沙粒和 7,462,639 颗水粒。坡体基层和场外水塘使用固定几何。
- `game/falls_grid.gd` 在两片沙地和四处水域铺设 37.5 mm 网格，初始化 139,023 颗沙粒和 2,296,894 颗水粒。瀑布落差约 8 m，水帘和浅滩共享网格。水帘颗粒进入池面附近的回收区并停留 0.1 秒后，求解器将它们送回崖顶空位。水流采用格点近似，上游水池为场景几何。
- `game/tide_grid.gd` 将 14,014,270 颗沙粒铺满潮汐沙海，三片浅滩包含 1,597,726 颗水粒，网格间距为 68.75 mm。四座沙丘的坡高全部来自平坦基底上堆放的沙粒。十块相邻沙床和三片浅滩各有独立的颗粒存储，粒子不跨分区迁移。浅滩的水层以初始沙床为下界，外海与远景使用场景几何。
- 潮汐沙海传入 `sand_surface_mask`，让引擎根据活跃沙床上从底部连续堆积的颗粒更新支撑高度。轮胎、车底和掉落的零件都能接触变化后的沙面。选线、对手和镜头使用初始地形采样。
- `game/race_world.gd` 按玩家位置与前方 0.36 秒的预测路段唤醒附近区域。前三关普通区域激活半径分别为 15、20、20 m。瀑布可从远处看到，提前至 76 m 激活。前三关驶离后继续计算 0.68 秒。第四关用预测路段向外扩展 4.5 m 的包围盒与各区的颗粒范围做相交检查，离开后继续计算 0.38 秒。休眠区保留显存中的状态并照常绘制。刚体和结构破坏持续推进。
- F3 的累计接触次数和冲量绝对值来自主车体在 GPU 上与颗粒的实际交换。同一个粒子可以多次参与接触。复位只移动主车并清除车速，保留场上材料分布、速度和计数。
- 三辆对手按轮胎下方的地形调整车身倾角，离开坡顶后按起跳速度和重力计算高度。它们沿路线行驶，不直接排开粒子，也没有玩家车的八件独立脱落求解。

## 从源码构建

先按照 [README](../README.md) 使用 Git 克隆工程。安装 Godot 4.7.2 和同版本的 Windows x86_64 导出模板后，在项目根目录执行下面的 PowerShell 命令。将示例中的路径改为本地安装位置。编辑器运行前请先安装 Regions 模块。从旧版 World 切换时，先把原来生成的 `addons/somevoxel/gpu/resident` 目录移到项目之外，避免残余依赖进入导出包。

```powershell
git submodule update --init --recursive
./somevoxel/godot/install-resident.ps1 -Module Regions -Destination (Join-Path (Get-Location).Path 'addons/somevoxel/gpu/resident')
./tests/verify-boundary.ps1
./build-windows.ps1 -Godot 'C:/Godot/Godot_v4.7.2-stable_win64.exe' -Template 'C:/Godot/templates/windows_release_x86_64.exe'
```

`build-windows.ps1` 接受 Godot 可执行文件及匹配的 Windows 导出模板路径。请按本机安装位置显式传入两个路径。脚本从空目录重新安装模块，校验着色器导入，调用 `tests/bake-grid.gd` 预计算越野赛道的初始沙水分布，再导出单文件 EXE。车辆和颗粒之间的相互作用在比赛中实时计算。直接从工程运行时，初始布局由后台线程生成。

打包脚本将独立可执行文件写到 `build/windows/SomeCar.exe`，并生成版本化的 ZIP。制作公开发行包时，将 [Godot 与第三方组件声明](THIRD-PARTY-NOTICES.txt) 和可执行文件一起放在 ZIP 根目录，再对最终 ZIP 计算 SHA-256。

打包时在独立桌面中检查选关、直道加速、三圈比赛、实时驾驶与漂移，并校验 ZIP 的 SHA-256。测试不会移动系统鼠标。日志及截图在 `build/verify` 下。

## 三关单圈录像

使用前面的命令安装插件并在 Godot 中完成一次资源导入。准备带 H.264 和 AAC 编码器的 FFmpeg，再从工程根目录运行下面的脚本。

```powershell
./record-laps.ps1 -Godot 'C:/Godot/Godot_v4.7.2-stable_win64.exe' -Ffmpeg 'C:/ffmpeg/bin/ffmpeg.exe'
```

脚本在独立桌面启动实际比赛场景，以固定 60 Hz 提交驾驶输入并逐帧采集 1920 × 1080 画面。第一关使用专家级对手并在首弯执行手刹漂移，另外两关使用竞速难度。转播镜头跟随实际车身，路障、碰撞、腾空和圈速来自游戏。录制从倒计时开始，保留第一次过线后的成绩镜头。测试不改写个人纪录。

`build/showcase/` 中包含带章节的 `SomeCar-Three-Laps.mp4`、三个独立 MP4 和 `laps.json`。每关须完整过线且零复位。转码后解码整部影片核对总帧数。可加 `-Encoder h264_nvenc` 使用 NVIDIA 编码器，或传入 `-Recordings @('目录1','目录2','目录3')` 对保留了 `race.mjpg`、`race.wav` 和 `lap.json` 的录像目录重新编码。

## 回归与短片

以下命令只让验证程序向车辆提供输入，物理结果和圈速均来自实际游戏。测试模式不修改个人记录。录像参数会写出 30 fps PNG 序列和同时间轴的 `audio.wav`。请选择已有的空目录。

```powershell
./build/windows/SomeCar.exe -- --race-test --captures=C:/Temp/race
./build/windows/SomeCar.exe -- --race-test --live --captures=C:/Temp/input
./build/windows/SomeCar.exe -- --race-test --live --menu
./build/windows/SomeCar.exe -- --race-test --live --sprint --captures=C:/Temp/sprint
./build/windows/SomeCar.exe -- --race-test --sky --captures=C:/Temp/sky
./build/windows/SomeCar.exe -- --race-test --tide --captures=C:/Temp/tide
./build/windows/SomeCar.exe -- --race-test --live --handling --bend --expert --captures=C:/Temp/turn
./build/windows/SomeCar.exe -- --race-test --live --handling --hold --expert --captures=C:/Temp/hold
./build/windows/SomeCar.exe -- --race-test --live --handling --desert --left --counter --captures=C:/Temp/slide
./build/windows/SomeCar.exe -- --race-test --desert --film --captures=C:/Temp/movie
```

加上 `--desert` 选择第二关，`--sky` 选择第三关，`--tide` 选择第四关。`--quick` 检查开局的接触、休眠与复位。另加 `--all-regions` 可以对比全量计算时的帧耗时。在沙漠跳坡前，自动试车根据出口弯度提前刹车。玩家驾驶时没有自动限速。完整比赛验证三圈、有效赛果、沿途碰撞、零件脱落后的质量守恒、材料接触、氮气、暂停和重开。第二、三关还检查每座跳台的落地记录。第四关在烘焙时沿五条线每米检查一次沙层，验证四座坡顶和三片浅滩的颗粒柱。跑圈时额外读取首坡的支撑高度，确认沙面受扰后出现超过一格的下降。`--live` 通过 Godot 的输入事件走实时键盘与异步回读路径，验证变线、复位和残骸保留。`--film` 录制倒计时与开局 16 秒。

加上 `--expert` 可用专家难度跑比赛。打包时在专家难度下跑两项公路测试，让前车先通过弯心。

- `--live --handling --bend` 持续右漂 1.1 秒后松开手刹，检查峰值侧滑角超过 25°，滑行和收车期间保留至少 84% 的入弯速度。
- `--live --handling --hold` 持续按住油门和空格 2.65 秒，中途短暂反打。检查漂移没有中断，修正后仍有超过 1.5 秒的接地侧滑，整段漂移超过 50 米。
- `--live --handling --desert --left --counter` 检验越野左漂和反打后松空格收车。三项测试均检查漂移距离、收车、氮气奖励和重新发车时的状态清理。

`--live --menu` 用键盘事件连续切换赛道和对手难度，记录输入处理和绘制耗时，并检查选关期间没有创建赛道或推进模拟。`--live --sprint` 接着在公路关持续按 W 跑完起步 100 米，记录加速、挡位和镜头参数。赛道上有可撞击的障碍物。

选关菜单的四张预览来自游戏自身。场景改动后，运行 `SomeCar.exe --resolution 1920x1080 -- --race-test --bake-menu --captures=C:/Temp/previews`，用生成的 `lineup0.png`、`lineup1.png`、`lineup2.png`、`lineup3.png` 更新 `art/` 下的同名文件。单独生成第三关或第四关预览时分别加上 `--sky` 或 `--tide`。第四关预览在试车进入第一片浅滩时拍摄。
