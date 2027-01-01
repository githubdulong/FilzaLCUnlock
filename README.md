# FilzaLCUnlock

简体中文 · [English](README.en.md)

在 LiveContainer 里运行 Filza（FilzaJailed27 / Filza 5.0.1）时，去掉启动时的「未激活」5 秒倒计时弹窗，并把设置页的授权状态显示为 **FULL ACTIVATED**。

## 功能

- 屏蔽 `-[TGPreferences commitCheckpoint]` 创建的未激活倒计时弹窗
- 强制 `-[TGPreferencesTableViewController updateLicense]` / `viewWillAppear:` 后 `Activated = YES`
- 把本地化 key `settings.trial` / `settings.not_activated` 显示为 `settings.full_activated`
- 把当前机器数据算出的校验码写入 Filza 的三张白名单表，避免 `viewDidAppear:` 抛 `Found cracker` 崩溃
- 写入诊断日志到应用 `tmp/filza_lc_unlock.log`（含 `probe` 计时点）

## 适用版本

- Filza 5.0.1 / FilzaJailed27 3.9.1（arm64）
- LiveContainer 注入的 dylib（放入 LiveContainer 的 Tweaks 目录）

> 白名单补丁依赖 Filza 主二进制的偏移（`0xcc11c` 等）与表首值 `7039`。内置校验：版本不匹配时会跳过写表而不是崩溃，此时设置页仍显示已激活，但部分页面可能抛 `Found cracker`。Filza 更新后若失效，需要对新 IPA 重新核对偏移。

## 构建

```bash
./build.sh
```

需要 macOS 与 Xcode 的 iPhoneOS SDK（`xcrun --sdk iphoneos`）。

## 原理简述

授权校验是混淆的 C 函数链（`_HKJ8782637655111` / `_LMJ8236722556444` / `_TUZ8266256544416` → `_ZTL7624417887` → `__uxvkppt_`），会读取 `NSUserDefaults` 中的序列号数据并比对三张 13×4 的白名单表。

本 dylib 只使用 ObjC runtime hook（不写 `__TEXT` 代码页，nsc 环境下代码页写不进去，而且内联补丁会触发 Filza 自身的反破解检查），再加一处对 `__DATA` 白名单表的写入。

## 免责声明

仅供本人设备上的学习与兼容性研究使用；请确保你拥有 Filza 的合法授权。
