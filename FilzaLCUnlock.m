// FilzaLCUnlock.dylib  (v2)
// 目标：Filza (FilzaJailed27 3.9.1 / Filza 5.0.1) 在 LiveContainer 中不再弹出「未激活 / 5 秒倒计时」提示，
//       并把激活状态显示为已购买。
//
// 背景（静态逆向 Filza 5.0.1 得到）：
//   - 未激活时，-[TGPreferences commitCheckpoint] 会创建 UIAlert（标题 settings.not_activated，
//     正文 settings.activate_filza_to_remove_this_screen + "N(s)" 倒计时），
//     并用 blindTimer（1 秒重复）不断刷新，5 秒后调用 -[TGPreferences dismissNagScreen] 关闭。
//   - 授权校验是混淆过的 C 函数链：_HKJ.../_LMJ.../_TUZ... 取数，_ZTL7624417887 比对，__uxvkppt_ 验证签名。
//   - 设置页的「激活状态」由 -[TGPreferencesTableViewController updateLicense] / -viewWillAppear:
//     写入 ivar Activated(BOOL, offset 0x9)。
//
// v2 采用对非越狱环境更友好的 ObjC runtime hook（不再依赖写 __TEXT 可执行页）：
//   1) -[TGPreferences commitCheckpoint] 置空        → 倒计时弹窗根本不会出现
//   2) -[TGPreferences dismissNagScreen] 置空        → 保险
//   3) -[TGPreferencesTableViewController viewWillAppear:]
//      / -updateLicense 调完后强制 Activated = YES 并刷新表格
//   4) NSBundle -localizedStringForKey:value:table: 把 settings.trial / settings.not_activated
//      映射为 settings.full_activated → 状态行显示 FULL ACTIVATED
//   （v3：移除机器码补丁 —— 实测内联补丁会触发 Filza 的「Found cracker」自校验异常并闪退）
//
// 另：会在应用 tmp 目录写 filza_lc_unlock.log，便于确认 dylib 是否真的被加载。

#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <mach-o/dyld.h>
#import <stdint.h>
#import <string.h>

static void fzlog(NSString *fmt, ...) {
    va_list ap; va_start(ap, fmt);
    NSString *s = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[FilzaLCUnlock] %@", s);
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"filza_lc_unlock.log"];
    FILE *f = fopen(path.fileSystemRepresentation, "a");
    if (f) { fprintf(f, "%s\n", s.UTF8String); fclose(f); }
}

#pragma mark - ObjC hooks

static void fz_noop_commitCheckpoint(id self, SEL _cmd) {
    // 原来这里会创建「未激活」倒计时 Alert，并启动 1 秒重复定时器。直接吞掉。
}

static void fz_noop_dismissNagScreen(id self, SEL _cmd) {
}

static void (*orig_updateLicense)(id, SEL);
static void (*orig_viewWillAppear)(id, SEL, BOOL);

static void fz_forceActivated(id self) {
    Ivar iv = class_getInstanceVariable(object_getClass(self), "Activated");
    if (!iv) return;
    ptrdiff_t off = ivar_getOffset(iv);
    *(BOOL *)((char *)(__bridge void *)self + off) = YES;
    id tv = ((id (*)(id, SEL))objc_msgSend)(self, sel_registerName("tableView"));
    if (tv) ((void (*)(id, SEL))objc_msgSend)(tv, sel_registerName("reloadData"));
}

static void fz_updateLicense(id self, SEL _cmd) {
    orig_updateLicense(self, _cmd);
    fz_forceActivated(self);
}

static void fz_viewWillAppear(id self, SEL _cmd, BOOL animated) {
    orig_viewWillAppear(self, _cmd, animated);
    fz_forceActivated(self);
}

static NSString *(*orig_localized)(id, SEL, NSString *, NSString *, NSString *);

static NSString *fz_localized(id self, SEL _cmd, NSString *key, NSString *value, NSString *table) {
    if (key) {
        if ([key isEqualToString:@"settings.trial"] || [key isEqualToString:@"settings.not_activated"])
            key = @"settings.full_activated";
    }
    return orig_localized(self, _cmd, key, value, table);
}

#pragma mark - 计时探针（定位 app 管理器转圈耗时）

static CFAbsoluteTime gShowT = 0;
static CFAbsoluteTime gPageT = 0;
static double gDiskTotal = 0;
static int gDiskCount = 0;

static BOOL (*orig_showLoading)(id, SEL);
static BOOL fz_showLoading(id self, SEL _cmd) {
    gShowT = CFAbsoluteTimeGetCurrent();
    gDiskTotal = 0; gDiskCount = 0;
    BOOL r = orig_showLoading(self, _cmd);
    fzlog(@"probe showLoadingProgress ret=%d", r);
    return r;
}

static void (*orig_hideLoading)(id, SEL);
static void fz_hideLoading(id self, SEL _cmd) {
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    fzlog(@"probe hideLoadingProgress after %.2fs (disk %.2fs / %d apps)",
          gShowT > 0 ? now - gShowT : -1.0, gDiskTotal, gDiskCount);
    orig_hideLoading(self, _cmd);
}

static void (*orig_doLoadingPage)(id, SEL);
static void fz_doLoadingPage(id self, SEL _cmd) {
    gPageT = CFAbsoluteTimeGetCurrent();
    orig_doLoadingPage(self, _cmd);
    fzlog(@"probe doLoadingPage %.2fs main=%d", CFAbsoluteTimeGetCurrent() - gPageT, [NSThread isMainThread]);
}

static void (*orig_loadExtCache)(id, SEL);
static void fz_loadExtCache(id self, SEL _cmd) {
    CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
    orig_loadExtCache(self, _cmd);
    fzlog(@"probe loadExentionToCacheIfNeeds %.2fs", CFAbsoluteTimeGetCurrent() - t);
}

static void (*orig_calcDisk)(id, SEL);
static void fz_calcDisk(id self, SEL _cmd) {
    CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
    orig_calcDisk(self, _cmd);
    gDiskTotal += CFAbsoluteTimeGetCurrent() - t;
    gDiskCount++;
}

#pragma mark - 白名单表补丁（让 _ZTL7624417887 恒返回 0）
// _ZTL(a,b,c) 判断三个校验值是否都在三张表里，全部命中才返回 0。
// 实测 a/b/c 是 HKJ/LMJ/TUZ 由 NSUserDefaults 数据算出来的校验码，未授权数据算出来的值不在表里 → 返回 1 →
// 各 viewDidAppear: 的防破解检查就会抛「Found cracker」。
// 所以这里先调这三个 C 函数拿到当前实际值，再把这些值（外加 viewWillAppear 用到的 2735）写进三张表，
// 不改任何代码页，纯数据页写入。
#define OFF_HKJ 0xcc11cu
#define OFF_LMJ 0xcc450u
#define OFF_TUZ 0xcc72cu
#define OFF_TBL 0xb6c050u

static void fz_patch_whitelist(void) {
    uintptr_t base = 0;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) {
        const char *n = _dyld_get_image_name(i);
        if (n && strstr(n, "Filza")) {
            uintptr_t h = (uintptr_t)_dyld_get_image_header(i);
            if (h && *(uint32_t *)(h + OFF_HKJ) == 0xd101c3ffu) { base = h; break; }
        }
    }
    if (!base) { fzlog(@"白名单补丁: 未找到 Filza 主镜像"); return; }
    if (*(int *)(base + OFF_TBL) != 7039) { fzlog(@"白名单补丁: 基址校验失败"); return; }
    int a = 0, b = 0, c = 0;
    @try {
        a = ((int (*)(void))(base + OFF_HKJ))();
        b = ((int (*)(void))(base + OFF_LMJ))();
        c = ((int (*)(void))(base + OFF_TUZ))();
    } @catch (NSException *e) {
        fzlog(@"白名单补丁: 调用校验函数异常 %@", e.reason);
        return;
    }
    fzlog(@"HKJ=%d LMJ=%d TUZ=%d", a, b, c);
    int *tbl = (int *)(base + OFF_TBL);
    for (int t = 0; t < 3; t++) {
        int *row = tbl + t * 13;
        row[9] = a; row[10] = b; row[11] = c; row[12] = 2735;
    }
    fzlog(@"白名单表已写入");
}

static void fz_hook_instance(Class cls, const char *selName, IMP repl, IMP *outOrig) {
    if (!cls) { return; }
    Method m = class_getInstanceMethod(cls, sel_registerName(selName));
    if (!m) { fzlog(@"方法不存在: %s.%s", class_getName(cls), selName); return; }
    if (outOrig) *outOrig = method_getImplementation(m);
    method_setImplementation(m, repl);
    fzlog(@"已 hook %s.%s", class_getName(cls), selName);
}

__attribute__((constructor)) static void FilzaLCUnlockInit(void) {
    @autoreleasepool {
        fzlog(@"loaded, images=%d main=%s", _dyld_image_count(), (char *)_dyld_get_image_name(0) ?: "?");

        Class prefs = objc_getClass("TGPreferences");
        if (prefs) {
            fz_hook_instance(prefs, "commitCheckpoint",
                             (IMP)fz_noop_commitCheckpoint, NULL);
            fz_hook_instance(prefs, "dismissNagScreen",
                             (IMP)fz_noop_dismissNagScreen, NULL);
        } else fzlog(@"找不到 TGPreferences");

        Class pvc = objc_getClass("TGPreferencesTableViewController");
        if (pvc) {
            fz_hook_instance(pvc, "updateLicense", (IMP)fz_updateLicense, (IMP *)&orig_updateLicense);
            fz_hook_instance(pvc, "viewWillAppear:", (IMP)fz_viewWillAppear, (IMP *)&orig_viewWillAppear);
        } else fzlog(@"找不到 TGPreferencesTableViewController");

        Class bundleCls = objc_getClass("NSBundle");
        if (bundleCls) {
            fz_hook_instance(bundleCls, "localizedStringForKey:value:table:",
                             (IMP)fz_localized, (IMP *)&orig_localized);
        }

        fz_patch_whitelist();

        Class avc = objc_getClass("TGApplicationsViewController");
        if (avc) {
            fz_hook_instance(avc, "showLoadingProgress", (IMP)fz_showLoading, (IMP *)&orig_showLoading);
            fz_hook_instance(avc, "hideLoadingProgress", (IMP)fz_hideLoading, (IMP *)&orig_hideLoading);
            fz_hook_instance(avc, "doLoadingPage", (IMP)fz_doLoadingPage, (IMP *)&orig_doLoadingPage);
        }
        Class theme = objc_getClass("ThemeManager");
        if (theme) {
            fz_hook_instance(theme, "loadExentionToCacheIfNeeds", (IMP)fz_loadExtCache, (IMP *)&orig_loadExtCache);
        }
        Class appItem = objc_getClass("ApplicationItem");
        if (appItem) {
            fz_hook_instance(appItem, "calculateDiskUsage", (IMP)fz_calcDisk, (IMP *)&orig_calcDisk);
        }
        fzlog(@"init done");
    }
}
