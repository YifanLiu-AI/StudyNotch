import AppKit
import OatsCore
import UniformTypeIdentifiers

@MainActor private final class NoteCommand: NSMenuItem {
    private let run: () -> Void
    init(_ label:String, run:@escaping () -> Void) {
        self.run=run
        super.init(title:label,action:#selector(invoke),keyEquivalent:"")
        target=self
    }
    required init(coder:NSCoder) { fatalError() }
    @objc private func invoke() { run() }
}

/// Use the configured output folder directly. Legacy Documents folders stay read-only here.
@MainActor final class TyporaLibrary: NSObject, NSMenuDelegate {
    private var model: AppModel { .shared }
    private var root: URL { model.settings.load().notesFolder }
    private let fm=FileManager.default
    private var archives:[URL] {
        let docs=fm.homeDirectoryForCurrentUser.appendingPathComponent("Documents",isDirectory:true)
        return ((try? fm.contentsOfDirectory(at:docs,includingPropertiesForKeys:nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("Documents - ") }
            .map { $0.appendingPathComponent("OpenOats",isDirectory:true) }
            .filter { $0.standardizedFileURL.path != root.standardizedFileURL.path && fm.fileExists(atPath:$0.path) }
    }

    private func entries() -> [MeetingEntry] {
        let legacy=archives
        return model.store.entries(notesFolder:root).map { original in
            var e=original
            if e.meetingFile == nil, let path=try? e.folder?.readStatus().meetingFile {
                let name=URL(fileURLWithPath:path).lastPathComponent
                let matches=legacy.map { $0.appendingPathComponent(name) }.filter { fm.fileExists(atPath:$0.path) }
                if matches.count==1 { e.meetingFile=matches[0] }
            }
            return e
        }
    }

    private func alert(_ title:String,_ message:String,action:String?=nil) -> Bool {
        let a=NSAlert()
        a.messageText=title
        a.informativeText=message
        if let action { a.addButton(withTitle:action);a.addButton(withTitle:"取消") }
        NSApp.activate(ignoringOtherApps:true)
        return a.runModal() == .alertFirstButtonReturn
    }

    private func launch(_ url:URL) {
        guard let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:"abnerworks.Typora") else {
            _=alert("找不到 Typora","请检查 Typora 是否已安装。")
            return
        }
        NSWorkspace.shared.open([url],withApplicationAt:app,configuration:.init()) { _,error in
            if let error { Task { @MainActor in NSAlert(error:error).runModal() } }
        }
    }

    func open(_ id:String?=nil) {
        guard let id,let entry=entries().first(where:{$0.id==id}) else {
            do { try fm.createDirectory(at:root,withIntermediateDirectories:true); launch(root) }
            catch { NSAlert(error:error).runModal() }
            return
        }
        if case .needsAttention(let reason)=entry.state,let folder=entry.folder {
            if alert("这次会议需要重新处理",reason,action:"重试") { model.enqueue(folder) }
            return
        }
        if let file=entry.meetingFile, file.pathExtension.lowercased()=="md" { launch(file) }
        else if let folder=entry.folder { NSWorkspace.shared.activateFileViewerSelecting([folder.url]) }
        else { open() }
    }

    func menu() -> NSMenu {
        let menu=NSMenu()
        menu.addItem(withTitle:"会议纪要",action:nil,keyEquivalent:"")
        menu.delegate=self
        return menu
    }

    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        menu.addItem(NoteCommand("导入音频…") { [self] in
            let panel=NSOpenPanel()
            panel.allowedContentTypes=[.audiovisualContent]
            NSApp.activate(ignoringOtherApps:true)
            if panel.runModal() == .OK,let url=panel.url {
                do { try model.importAudio([url]) } catch { NSAlert(error:error).runModal() }
            }
        })
        for dir in archives {
            menu.addItem(NoteCommand("在 Typora 打开旧纪要 · "+dir.deletingLastPathComponent().lastPathComponent) { [self] in launch(dir) })
        }
        menu.addItem(.separator())
        for e in entries() {
            let day=e.date.formatted(.dateTime.month().day().hour().minute())
            let title=day+"   "+String(e.title.prefix(38))
            let row=menu.addItem(withTitle:title,action:nil,keyEquivalent:"")
            let actions=NSMenu()
            row.submenu=actions
            if let file=e.meetingFile, file.pathExtension.lowercased()=="md" {
                actions.addItem(NoteCommand("在 Typora 打开") { [self] in launch(file) })
                actions.addItem(NoteCommand("在访达中显示纪要") { NSWorkspace.shared.activateFileViewerSelecting([file]) })
                if e.folder != nil && !e.isBusy {
                    actions.addItem(NoteCommand("T3 Plan…") { [self] in plan(e.id) })
                }
            }
            if let folder=e.folder {
                actions.addItem(NoteCommand("在访达中显示录音目录") { NSWorkspace.shared.activateFileViewerSelecting([folder.url]) })
                if case .needsAttention = e.state {
                    row.title="⚠ "+title
                    actions.addItem(NoteCommand("查看错误并重试…") { [self] in open(e.id) })
                } else if !e.isBusy && !e.audioFiles.isEmpty {
                    actions.addItem(NoteCommand("重新处理…") { [self] in
                        guard alert("重新处理这次录音？","将按当前设置重新转写并生成纪要。",action:"继续") else {return}
                        do {try model.reprocess(e)} catch {NSAlert(error:error).runModal()}
                    })
                }
            }
        }
    }

    private func plan(_ id:String, target:String?=nil) {
        guard target != nil || alert("启动 T3 Plan？","将向 T3 委派这次会议，并以全部权限启动。",action:"启动") else {return}
        let args=["plan",id]+(target.map { ["--target",$0] } ?? [])
        Task {
            do {
                let result=try await Task.detached { try MeetingDelegationCLI.run(args) }.value
                if result.state=="launched",let link=result.url,let url=URL(string:link) {
                    NSWorkspace.shared.open(url)
                } else if let choices=result.candidates,!choices.isEmpty {
                    let a=NSAlert()
                    a.messageText="选择 T3 项目"
                    for c in choices { a.addButton(withTitle:c.environment+" · "+c.project) }
                    a.addButton(withTitle:"取消")
                    let index=a.runModal().rawValue-NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
                    if choices.indices.contains(index) {plan(id,target:choices[index].id)}
                } else { _=alert("T3 Plan",result.state) }
            } catch { NSAlert(error:error).runModal() }
        }
    }
}
