# 雾屿馆杀人事件

推理悬疑 AVG，用 Godot 4.8 做的。台风夜，孤岛上的洋馆，画室从里面反锁，馆主死在画架旁。六个在场的人各说各话，10 个结局，剧本约 1.4 万字。

剧本、美术、音频都由 AI 生成。

## 怎么玩

**直接玩**：到 [Releases](../../releases) 下载 `MistIsleManor.exe`，双击就能开，单文件、不用安装。

**用引擎打开**：用 Godot 4.8 打开 `project.godot`，按 F5。

**用脚本启动**：双击 `运行游戏.bat`。里面写死了本机的 Godot 路径，换机器要改。

## 操作

| 操作 | 按键 |
| --- | --- |
| 推进对话 | 鼠标左键 / 空格 / 回车 |
| 自动播放 | A |
| 快进 | S |
| 回想 | L |
| 线索簿 | C |
| 设置；关闭当前界面 | Esc |

游戏内右上角还有 自动、快进、存档、读档、线索、回想、设置、标题 八个按钮。

存档有 14 个槽位：自动、快速、1～12。出现章节卡、选项、指证时各自动存一次，点「标题」回标题前也会存一次；标题界面的「继续游戏」读的是最近一次存档。

## 内容

- **剧本**：6 个文件。序章 + 第一章～第三章（c00～c03），加上坏结局（end_bad）和真结局（end_true），共 1265 条指令、798 句台词、约 1.4 万字。
- **线索**：20 条，分现场、物证、文书、证词四组，调查到就自动收进线索簿。
- **指证**：6 处。从已拿到的线索里挑一条出示，答错记一次失误。
- **结局**：10 个——1 个真结局、1 个隐藏结局、1 个普通结局、7 个坏结局。
- **CG**：5 张。
- **图鉴**：结局 / CG / 角色三页，通关后自动解锁。

## 角色

| 角色 | 身份 |
| --- | --- |
| 陆寻 | 男主角（玩家视角），油画修复师 |
| 林夏 | 生活助理 |
| 沈知微 | 馆主的侄女 · 策展人 |
| 周景行 | 画商 |
| 许清源 | 私人医生 |
| 秦伯 | 管家 |
| 唐一帆 | 学生画家 |
| 沈墨卿 | 雾屿馆馆主 · 死者 |

游戏里「结局与图鉴 → 角色」页有每个人的介绍。

<details>
<summary>结局条件（剧透）</summary>

判定只看四个变量：`linxia_trust`（林夏信任度，最多 3）、`solve`（指证答对次数）、`miss`（失误次数）、`route`（第三章指对凶手后记为 `xu`）。

| 结局 | 条件 |
| --- | --- |
| 雾散之后（真结局） | 第三章指对凶手，动机指证也答对，选「请把医疗箱打开」并且林夏信任度 ≥ 2（箱子打得开），但信任度没到 3 |
| 最后一幅画（隐藏结局） | 同上，且信任度 = 3 |
| 未闭合的环（普通结局） | 指对了凶手，但医疗箱没打开（选了「等警察来搜」，或信任度 < 2） |
| 替罪的侄女 / 画商的替身 / 沉默的管家 / 被撕掉的画 | 第三章指错凶手 |
| 无人相信 | 第二章 4 处指证全部答错（失误累计到 4） |
| 海雾 | 第一章夜里选一个人回画室 |
| 不了了之 | 第三章开头选「等警察来了再说」 |

信任度只有三个来源：第一章选「林夏，跟我一起守着客厅」，第二章选「你的记性比我的好，拜托了」，第二章对唐一帆说「能说出来，就不算太晚」。

</details>

## 目录结构

```
scripts/      VN 引擎：game.gd（全局状态、存档、设置）、main.gd（演出与界面）、
              script_parser.gd（剧本解析）、screen_*.gd（标题 / 存读档 / 回想 / 线索 / 指证 / 设置 / 图鉴）
data/script/  剧本，纯文本，可以直接改
data/         characters.json、endings.json、cgs.json、clues.json
art/ch/<id>/  立绘 31 张（7 个角色）
art/bg/       背景 12 张
art/cg/       CG 5 张
art/ui/       标题画面
audio/bgm/    BGM 7 首
audio/se/     音效 4 个
tools/        校验、自测与回归测试脚本
```

## 改剧本

剧本是纯文本，一行一条指令：

```
// 注释
旁白文字
linxia: 「陆老师，您需要什么？」
linxia[think]: 换表情说话

@chapter 序章　雾屿
@bg studio 0.8              背景，第二个参数是淡入秒数
@cg cg_crime / @hidecg
@bgm calm / @bgmstop / @se door
@amb rain / @ambstop        环境音，循环播放
@show linxia normal center 0.4     角色 表情 站位 淡入秒数
@hide linxia 0.3 / @hideall 0.3
@expr linxia think / @move linxia left 0.3
@effect linxia_trust+1
@clue body                  获得线索，名称与描述取自 data/clues.json
@label 名字 / @jump 标签 / @jump 文件#标签
@if 条件 / @else / @endif
@wait 1.0 / @fadein 0.5 / @fadeout 0.5 / @flash / @shake
@hideui / @showui / @toast 文本
@ending id 标题
```

选项的写法。`@choice` 后面可以直接写问题，会显示在对话框里：

```
@choice 真正的死亡时间，是几点？
> 二十一点半 -> time_ng {miss+=1}
> 二十二点整 -> time_ok {solve+=1}
```

指证的写法。从线索簿里选一条出示，`*` 是答错时的兜底分支：

```
@present 她坚称今晚没进过画室。你要出示什么？
> earring -> zw_ok {solve+=1}
> * -> zw_ng {miss+=1}
```

站位有 farleft、left、center、right、farright 五种。表情名对应 `art/ch/<角色>/<表情>.png`。

## 校验与自测

改完剧本先跑一遍，能拦住资源缺失、跳转目标不存在、标签重复、站位名写错、指证时手上没有正确线索、结局不可达这类问题：

```powershell
godot --headless --path . --script res://tools/validate.gd   # 静态校验
godot --headless --path . --script res://tools/selftest.gd   # 全分支模拟与结局可达性
godot --path . res://tools/load_test.tscn                    # 存读档回归
godot --path . res://tools/hud_test.tscn                     # 指证期间 HUD 点击
```

Windows 上把 `godot` 换成 `Godot_v4.8-stable_win64_console.exe` 的完整路径。

## 导出

工程里已经配好「Windows Desktop」预设（单文件、pck 内嵌）。要先装好对应版本的导出模板，然后在编辑器里 项目 → 导出，或者用命令行：

```powershell
godot --headless --path . --export-release "Windows Desktop" build/MistIsleManor.exe
```

## 说明

- 存档、设置、图鉴进度存在系统的用户数据目录里，不在工程里。Windows 上是 `%APPDATA%\Godot\app_userdata\雾屿馆杀人事件\`。
- 画面是 1280×720，窗口可以随便拉大缩小。
- 选项显示时按 S 会挂上快进，选完会接着快进；快进按钮会高亮，看得出来。
- 本仓库没有设置许可证。
