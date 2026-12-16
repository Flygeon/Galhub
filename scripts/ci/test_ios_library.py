"""Run the shipping Swift model, scan, launch and backup logic on synthetic folders only."""
import subprocess
import sys
import tempfile
from pathlib import Path

text = Path(sys.argv[1]).read_text(encoding='utf-8')

def section(start, end):
    first = text.index(start)
    return text[first:text.index(end, first)]

source = 'import Foundation\n' + section('struct NlsOption:', 'final class GameLibrary:')
source += '''
final class GameLibrary {
    let fm = FileManager.default
    let documentsDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        .appendingPathComponent("Documents", isDirectory: true)
    var documentsGamesDir: URL { documentsDir.appendingPathComponent("siglus", isDirectory: true) }
    var games = [GameEntry]()
    var unsupported = [UnsupportedGame]()
    var isBusy = false
    var notice: String?
    var errorMessage = ""
    var activeGame: GameEntry?
    func save() {}
    func showError(_ msg: String) { errorMessage = msg }
    func stableId(for path: String) -> String { path }
    func refreshTitle(_ game: inout GameEntry) { fatalError() }
    func scan(_ probe: ProbedGame) { applyScan([probe], previous: games, announceNew: false) }
''' + section('    private func applyScan(', '    private func refreshTitle(')
source += section('    func setResourceLanguage(', '    func remove(game:') + section('    @discardableResult\n    func launch(', '    // MARK: - Helpers')
source += r'''
}
let lib = GameLibrary()
try lib.fm.createDirectory(at: lib.documentsGamesDir, withIntermediateDirectories: true)
let root = lib.documentsGamesDir.appendingPathComponent("game")
let saves = root.appendingPathComponent("savedata")
try lib.fm.createDirectory(at: saves, withIntermediateDirectories: true)
let scene = root.appendingPathComponent("Scene.chs")
try Data([42]).write(to: scene)
try Data([43]).write(to: root.appendingPathComponent("Gameexe.chs"))
try Data([44]).write(to: saves.appendingPathComponent("slot.sav"))
let old = Data(#"[{"id":"old","title":"Demo","rootPath":"/old/Documents/siglus/game","addedAtUnix":1}]"#.utf8)
lib.games = try JSONDecoder().decode([GameEntry].self, from: old)
let probe = ProbedGame(id: "current", root: root.path, engine: "siglus", engine_name: nil, supported: true,
    unsupported_reason: nil, title: "Demo", cover: nil, cover_kind: nil, nls: nil, nls_options: nil)
lib.scan(probe)
precondition(lib.games[0].resourceLanguage == "ja" && lib.games[0].addedAtUnix == 1)
lib.setResourceLanguage("chs", for: lib.games[0])
lib.games = try JSONDecoder().decode([GameEntry].self, from: JSONEncoder().encode(lib.games))
lib.scan(probe)
precondition(lib.games[0].resourceLanguage == "chs")
let backups = lib.documentsDir.appendingPathComponent("RewritePLUS-Backups")
try Data([0]).write(to: backups)
precondition(!lib.launch(game: lib.games[0]) && lib.activeGame == nil)
try lib.fm.removeItem(at: backups)
precondition(lib.launch(game: lib.games[0]) && lib.activeGame?.resourceLanguage == "chs")
precondition(lib.launch(game: lib.games[0]))
let dirs = try lib.fm.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
let original = try Data(contentsOf: dirs[0].appendingPathComponent("slot.sav"))
precondition(dirs.count == 1 && original == Data([44]))
lib.activeGame = nil
try lib.fm.removeItem(at: scene)
lib.scan(probe)
precondition(!lib.launch(game: lib.games[0]) && lib.activeGame == nil)
lib.setResourceLanguage("ja", for: lib.games[0])
precondition(lib.launch(game: lib.games[0]) && lib.activeGame?.resourceLanguage == "ja")
print("Swift: legacy library, changed container, rescan, save snapshot and missing-resource handling passed")
'''
with tempfile.TemporaryDirectory() as directory:
    test = Path(directory) / 'main.swift'
    test.write_text(source, encoding='utf-8')
    subprocess.run(['xcrun', 'swift', str(test), directory], check=True)
