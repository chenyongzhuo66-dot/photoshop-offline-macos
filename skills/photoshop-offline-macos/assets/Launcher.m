#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <libproc.h>
#import <os/log.h>
#import <spawn.h>
#import <crt_externs.h>
#import <sys/wait.h>

extern int sandbox_check(pid_t, const char *, int, ...);
static NSString *program;

static NSString *sessionID(pid_t pid) {
    struct proc_bsdinfo info = {0};
    if (proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof(info)) != sizeof(info)) return nil;
    return [NSString stringWithFormat:@"%d-%llu-%llu", pid, info.pbi_start_tvsec, info.pbi_start_tvusec];
}

static BOOL isPhotoshop(pid_t pid) {
    char path[PROC_PIDPATHINFO_MAXSIZE];
    return pid > 0 && proc_pidpath(pid, path, sizeof(path)) > 0 && strcmp(program.fileSystemRepresentation, path) == 0;
}

static pid_t findPhotoshop(void) {
    int size = proc_listpids(PROC_ALL_PIDS, 0, NULL, 0);
    if (size <= 0) return -1;
    NSMutableData *data = [NSMutableData dataWithLength:(NSUInteger)size + 4096];
    pid_t *pids = data.mutableBytes;
    int used = proc_listpids(PROC_ALL_PIDS, 0, pids, (int)data.length);
    if (used <= 0 || used == (int)data.length) return -1;
    pid_t found = 0;
    for (int i = 0; i < used / (int)sizeof(pid_t); ++i) {
        if (isPhotoshop(pids[i])) {
            if (found) return -1;
            found = pids[i];
        }
    }
    return found;
}

static OSStatus sendDocuments(pid_t pid, NSArray<NSURL *> *files) {
    NSAppleEventDescriptor *target = [NSAppleEventDescriptor descriptorWithProcessIdentifier:pid];
    NSAppleEventDescriptor *event = [NSAppleEventDescriptor appleEventWithEventClass:kCoreEventClass eventID:kAEOpenDocuments targetDescriptor:target returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
    NSAppleEventDescriptor *list = [NSAppleEventDescriptor listDescriptor];
    for (NSURL *file in files) {
        [list insertDescriptor:[NSAppleEventDescriptor descriptorWithFileURL:file] atIndex:0];
    }
    [event setParamDescriptor:list forKeyword:keyDirectObject];
    // Address the verified process directly. A workspace open-by-URL could start the original app.
    return AESendMessage(event.aeDesc, NULL, kAENoReply | kAENeverInteract, kAEDefaultTimeout);
}

@interface Launcher : NSObject <NSApplicationDelegate>
@property(nonatomic, strong) NSMutableOrderedSet<NSURL *> *files;
@property(nonatomic) pid_t target;
@property(nonatomic) BOOL started;
@property(nonatomic) BOOL scheduled;
@property(nonatomic) BOOL stopping;
@property(nonatomic) NSTimeInterval deadline;
@end

@implementation Launcher
- (instancetype)init {
    if ((self = [super init])) _files = [NSMutableOrderedSet orderedSet];
    return self;
}
- (void)fail:(NSString *)message {
    self.stopping = YES;
    os_log_error(OS_LOG_DEFAULT, "offline launcher: %{public}@", message);
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Photoshop 离线启动";
    alert.informativeText = message;
    [alert addButtonWithTitle:@"好"];
    [NSApp activateIgnoringOtherApps:YES];
    [alert runModal];
    [NSApp terminate:nil];
}
- (void)schedule:(NSTimeInterval)delay {
    if (self.scheduled || self.stopping) return;
    self.scheduled = YES;
    [self performSelector:@selector(deliver) withObject:nil afterDelay:delay];
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.started = YES;
    [self schedule:0.15];
}
- (void)application:(NSApplication *)application openURLs:(NSArray<NSURL *> *)urls {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(exitIfIdle) object:nil];
    for (NSURL *url in urls) {
        if (url.isFileURL) [self.files addObject:url];
    }
    if (self.started) [self schedule:0];
}
- (void)exitIfIdle {
    if (!self.files.count && !self.scheduled) [NSApp terminate:nil];
}
- (void)deliver {
    self.scheduled = NO;
    if (self.stopping) return;
    if (!self.target) {
        self.deadline = NSProcessInfo.processInfo.systemUptime + 120;
        self.target = findPhotoshop();
        if (self.target < 0) {
            [self fail:@"无法确定要使用的 Photoshop 进程。请保存文件并退出 Photoshop 后重试。"];
            return;
        }
        if (!self.target) {
            NSString *profile = [NSBundle.mainBundle pathForResource:@"offline" ofType:@"sb"];
            if (!profile || ![NSFileManager.defaultManager isExecutableFileAtPath:program]) {
                [self fail:@"找不到指定版本的 Photoshop 或离线配置。"];
                return;
            }
            char *args[] = {"sandbox-exec", "-f", (char *)profile.fileSystemRepresentation, (char *)program.fileSystemRepresentation, NULL};
            pid_t child = 0;
            int error = posix_spawn(&child, "/usr/bin/sandbox-exec", NULL, NULL, args, *_NSGetEnviron());
            if (error) { [self fail:[NSString stringWithFormat:@"无法启动 Photoshop（%s）。", strerror(error)]]; return; }
            self.target = child;
            NSString *session = sessionID(child);
            if (session) {
                [NSUserDefaults.standardUserDefaults setObject:session forKey:@"offlineSession"];
            }
        }
    }
    BOOL timedOut = NSProcessInfo.processInfo.systemUptime >= self.deadline;
    if (!isPhotoshop(self.target)) {
        if (!timedOut && kill(self.target, 0) == 0 && waitpid(self.target, NULL, WNOHANG) != self.target) { [self schedule:0.25]; return; }
        [self fail:@"Photoshop 未完成启动。请查看系统提示后再双击文件。"];
        return;
    }
    NSString *session = sessionID(self.target);
    if (!session || ![session isEqualToString:[NSUserDefaults.standardUserDefaults stringForKey:@"offlineSession"]] ||
        sandbox_check(self.target, "network-outbound", 0) != 1 ||
        sandbox_check(self.target, "network-inbound", 0) != 1 ||
        sandbox_check(self.target, "lsopen", 0) != 1) {
        [self fail:@"当前 Photoshop 没有使用离线限制。请先保存并按 ⌘Q 退出原版 Photoshop，再双击文件。"];
        return;
    }
    if (self.files.count) {
        OSStatus status = sendDocuments(self.target, self.files.array);
        if (status != noErr) {
            if (!timedOut && (status == procNotFound || status == connectionInvalid || status == errAETimeout)) {
                [self schedule:0.3]; return;
            }
            [self fail:[NSString stringWithFormat:@"Photoshop 未能接收文件（%d）。请处理 Photoshop 窗口里的提示后重试。", (int)status]];
            return;
        }
        os_log(OS_LOG_DEFAULT, "offline launcher delivered %lu document(s) to pid %d", (unsigned long)self.files.count, self.target);
        [self.files removeAllObjects];
    }
    [[NSRunningApplication runningApplicationWithProcessIdentifier:self.target] activateWithOptions:0];
    [self performSelector:@selector(exitIfIdle) withObject:nil afterDelay:0.4];
}
@end

int main(void) {
    @autoreleasepool {
        program = [NSBundle.mainBundle objectForInfoDictionaryKey:@"OfflineTargetExecutable"];
        if (!program.isAbsolutePath) return 1;
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Launcher *delegate = [[Launcher alloc] init];
        app.delegate = delegate;
        [app run];
        (void)delegate;
    }
    return 0;
}
