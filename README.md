# Galisland White Box Fix

修复 Galisland 启动时出现的 `about:blank` 白色空白窗口。

## 问题原因

Galisland 启动时会自动初始化本地 Puppeteer/Edge 代理。在部分电脑上，这个后台 Edge 实例会显示成一个空白白框，挡住主界面。

这个脚本只禁用启动时的自动初始化：

```js
initPuppeteer();
```

会被替换为：

```js
/*no autostart*/
```

Galisland 主界面和游戏库功能不受影响。

## 使用方法

把 `fix_galisland_whitebox.bat` 放到 `Galisland.exe` 同一个文件夹里，然后双击运行。

例如：

```text
I:\Galisland\fix_galisland_whitebox.bat
```

也可以在命令行指定 Galisland 路径：

```bat
fix_galisland_whitebox.bat "I:\Galisland"
```

## 恢复原版

脚本第一次运行时会自动备份原始 `app.asar`。

如果要恢复：

```bat
fix_galisland_whitebox.bat /restore
```

或者指定路径：

```bat
fix_galisland_whitebox.bat /restore "I:\Galisland"
```
