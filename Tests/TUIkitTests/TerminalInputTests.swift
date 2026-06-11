//  🖥️ TUIKit — Terminal UI Kit for Swift
//  TerminalInputTests.swift
//
//  Created by LAYERED.work
//  License: MIT

import Foundation
import Testing

#if canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#elseif canImport(Darwin)
    import Darwin
#endif

@testable import TUIkit

// MARK: - Input Capture Helper

/// Feeds bytes through `STDIN_FILENO` while running `body`.
///
/// `Terminal` reads from the process stdin file descriptor directly. The tests
/// use a pipe to reproduce the byte stream a terminal sends after an IME commits
/// text, then restore stdin before returning.
@MainActor
private func withStdinBytes<T>(_ bytes: [UInt8], _ body: () throws -> T) rethrows -> T {
    var pipeFDs: [Int32] = [0, 0]
    pipe(&pipeFDs)

    let savedStdin = dup(STDIN_FILENO)
    dup2(pipeFDs[0], STDIN_FILENO)

    _ = bytes.withUnsafeBufferPointer { buffer in
        guard let baseAddress = buffer.baseAddress else { return 0 }
        return write(pipeFDs[1], baseAddress, buffer.count)
    }
    close(pipeFDs[1])

    defer {
        dup2(savedStdin, STDIN_FILENO)
        close(savedStdin)
        close(pipeFDs[0])
    }

    return try body()
}

// MARK: - Terminal Input Tests

@Suite("Terminal Input Tests", .serialized)
@MainActor
struct TerminalInputTests {

    @Test("readKeyEvent reads committed CJK IME text as one UTF-8 character")
    func readKeyEventReadsCommittedCJKText() {
        let terminal = Terminal()
        let event = withStdinBytes(Array("哈".utf8)) {
            terminal.readKeyEvent()
        }

        #expect(event?.key == .character("哈"))
    }

    @Test("readKeyEvent reads each UTF-8 scalar separately from a committed phrase")
    func readKeyEventReadsCommittedPhraseOneScalarAtATime() {
        let terminal = Terminal()
        let events = withStdinBytes(Array("哈哈".utf8)) {
            [terminal.readKeyEvent(), terminal.readKeyEvent()]
        }

        #expect(events[0]?.key == .character("哈"))
        #expect(events[1]?.key == .character("哈"))
    }

    @Test("readKeyEvent still reads ASCII as a single key event")
    func readKeyEventStillReadsASCII() {
        let terminal = Terminal()
        let event = withStdinBytes(Array("a".utf8)) {
            terminal.readKeyEvent()
        }

        #expect(event?.key == .character("a"))
    }
}
