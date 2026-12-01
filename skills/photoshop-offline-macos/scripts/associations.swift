import AppKit
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let args = Array(CommandLine.arguments.dropFirst())
let ws = NSWorkspace.shared
guard args == ["status"] || (args.count == 2 && args.first == "set") else {
    fail("用法：swift associations.swift status 或 swift associations.swift set '/路径/目标.app'")
}
let target = args.count == 2 ? URL(fileURLWithPath: args[1]).standardizedFileURL : nil
if let target, Bundle(url: target)?.executableURL == nil { fail("指定的应用不存在或没有可执行文件。") }

for name in ["com.adobe.photoshop-image", "com.adobe.photoshop-large-image"] {
    guard let type = UTType(name) else { fail("系统未注册文件类型 " + name) }
    if let target {
        var finished = false
        var failure: Error?
        ws.setDefaultApplication(at: target, toOpen: type) { error in
            DispatchQueue.main.async { failure = error; finished = true }
        }
        while !finished { RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1)) }
        if let failure { fail(name + " " + failure.localizedDescription) }
        if ws.urlForApplication(toOpen: type)?.resolvingSymlinksInPath().path != target.resolvingSymlinksInPath().path {
            fail(name + " 默认应用读回验证失败。请运行 status 查看当前关联。")
        }
    }
    print(name + " → " + (ws.urlForApplication(toOpen: type)?.path ?? "未设置"))
}
