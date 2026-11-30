#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${ROOT_DIR}"

if swift test 2>/tmp/picpicker_spm_test_err.log; then
    exit 0
fi

echo "Notice: swift test unavailable on this CLT host; running PicPickerCoreTests via direct swiftc + XCTest harness..."

SDK_PATH="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
if [[ ! -d "${SDK_PATH}" ]]; then
    SDK_PATH="$(xcrun --show-sdk-path)"
fi
ARCH="$(uname -m)"
BUILD_TMP="${ROOT_DIR}/.build/swiftc-tests"
rm -rf "${BUILD_TMP}"
mkdir -p "${BUILD_TMP}/PicPicker_PicPickerCore.bundle"
cp -R Sources/PicPickerCore/Resources/* "${BUILD_TMP}/PicPicker_PicPickerCore.bundle/"

cat > "${BUILD_TMP}/resource_bundle_accessor.swift" <<EOF
import Foundation

extension Foundation.Bundle {
    static let module: Bundle = {
        let url = URL(fileURLWithPath: "${BUILD_TMP}/PicPicker_PicPickerCore.bundle")
        return Bundle(url: url) ?? Bundle.main
    }()
}
EOF

# Build PicPickerCore with @testable enabled
swiftc -Onone -enable-testing -swift-version 5 -sdk "${SDK_PATH}" -target "${ARCH}-apple-macosx14.0" \
    -emit-library -emit-module -module-name PicPickerCore \
    -emit-module-path "${BUILD_TMP}/PicPickerCore.swiftmodule" \
    -o "${BUILD_TMP}/libPicPickerCore.dylib" \
    -Xlinker -install_name -Xlinker "@rpath/libPicPickerCore.dylib" \
    Sources/PicPickerCore/Models/*.swift \
    Sources/PicPickerCore/Services/*.swift \
    Sources/PicPickerCore/Localization/*.swift \
    Sources/PicPickerCore/State/*.swift \
    "${BUILD_TMP}/resource_bundle_accessor.swift"

# Lightweight XCTest shim for CommandLineTools without Xcode's XCTest.framework
cat > "${BUILD_TMP}/XCTestShim.swift" <<'EOF'
import Foundation

open class XCTestCase: NSObject {
    public required override init() { super.init() }
    open func setUp() {}
    open func setUp() async throws {}
    open func setUpWithError() throws {}
    open func tearDown() {}
    open func tearDown() async throws {}
    open func tearDownWithError() throws {}
}

public final class TestRunnerState {
    public static var failures: [String] = []
    public static var passed = 0
    public static var failed = 0
}

public func XCTAssertEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let lhs = try a(), rhs = try b()
        if lhs != rhs {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertEqual failed: (\(lhs)) != (\(rhs)) \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertNotEqual<T: Equatable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let lhs = try a(), rhs = try b()
        if lhs == rhs {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertNotEqual failed: (\(lhs)) == (\(rhs)) \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertTrue(_ expr: @autoclosure () throws -> Bool, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if !(try expr()) {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertTrue failed \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertFalse(_ expr: @autoclosure () throws -> Bool, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try expr() {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertFalse failed \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertNil(_ expr: @autoclosure () throws -> Any?, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try expr() != nil {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertNil failed \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertNotNil(_ expr: @autoclosure () throws -> Any?, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        if try expr() == nil {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertNotNil failed \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertGreaterThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let lhs = try a(), rhs = try b()
        if !(lhs > rhs) {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertGreaterThan failed: (\(lhs)) <= (\(rhs)) \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertGreaterThanOrEqual<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let lhs = try a(), rhs = try b()
        if !(lhs >= rhs) {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertGreaterThanOrEqual failed: (\(lhs)) < (\(rhs)) \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertLessThan<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let lhs = try a(), rhs = try b()
        if !(lhs < rhs) {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertLessThan failed: (\(lhs)) >= (\(rhs)) \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTAssertLessThanOrEqual<T: Comparable>(_ a: @autoclosure () throws -> T, _ b: @autoclosure () throws -> T, _ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    do {
        let lhs = try a(), rhs = try b()
        if !(lhs <= rhs) {
            TestRunnerState.failures.append("\(file):\(line): XCTAssertLessThanOrEqual failed: (\(lhs)) > (\(rhs)) \(msg)")
        }
    } catch {
        TestRunnerState.failures.append("\(file):\(line): threw error: \(error)")
    }
}

public func XCTFail(_ msg: String = "", file: StaticString = #file, line: UInt = #line) {
    TestRunnerState.failures.append("\(file):\(line): XCTFail \(msg)")
}

public func XCTUnwrap<T>(_ expr: @autoclosure () throws -> T?, _ msg: String = "", file: StaticString = #file, line: UInt = #line) throws -> T {
    if let val = try expr() { return val }
    let errMsg = "\(file):\(line): XCTUnwrap failed \(msg)"
    TestRunnerState.failures.append(errMsg)
    throw NSError(domain: "XCTestShim", code: 1, userInfo: [NSLocalizedDescriptionKey: errMsg])
}
EOF

# Build XCTest shim module
swiftc -Onone -swift-version 5 -sdk "${SDK_PATH}" -target "${ARCH}-apple-macosx14.0" \
    -emit-library -emit-module -module-name XCTest \
    -emit-module-path "${BUILD_TMP}/XCTest.swiftmodule" \
    -o "${BUILD_TMP}/libXCTest.dylib" \
    -Xlinker -install_name -Xlinker "@rpath/libXCTest.dylib" \
    "${BUILD_TMP}/XCTestShim.swift"

# Auto-generate main runner discovering all test* methods across all 5 test classes
python3 - <<'PYEOF' > "${BUILD_TMP}/TestMain.swift"
import glob, re

classes = []
for path in sorted(glob.glob("Tests/PicPickerCoreTests/*.swift")):
    src = open(path).read()
    cls_match = re.search(r'(@MainActor\s+)?final class (\w+):\s*XCTestCase', src)
    if not cls_match:
        continue
    is_main_actor = bool(cls_match.group(1))
    cls_name = cls_match.group(2)
    methods = re.findall(r'func (test\w+)\(\)\s*(async)?\s*(throws)?', src)
    classes.append((cls_name, is_main_actor, methods))

print("import Foundation")
print("import XCTest")
print("")
print("@main struct PicPickerTestRunner {")
print("    static func main() async {")
print("        var total = 0")
for cls_name, is_main_actor, methods in classes:
    for m_name, is_async, is_throws in methods:
        print(f'        total += 1')
        print(f'        do {{')
        print(f'            TestRunnerState.failures.removeAll()')
        if is_main_actor:
            print(f'            let t = await MainActor.run {{ {cls_name}() }}')
            print(f'            try await t.setUp()')
            print(f'            try await MainActor.run {{ try t.setUpWithError() }}')
            if is_async:
                print(f'            {"try " if is_throws else ""}await t.{m_name}()')
            else:
                print(f'            try await MainActor.run {{ {"try " if is_throws else ""}t.{m_name}() }}')
            print(f'            try await t.tearDown()')
            print(f'            try await MainActor.run {{ try t.tearDownWithError() }}')
        else:
            print(f'            let t = {cls_name}()')
            print(f'            try await t.setUp()')
            print(f'            try t.setUpWithError()')
            call = f'{"try " if is_throws else ""}{"await " if is_async else ""}t.{m_name}()'
            print(f'            {call}')
            print(f'            try await t.tearDown()')
            print(f'            try t.tearDownWithError()')
        print(f'            if TestRunnerState.failures.isEmpty {{')
        print(f'                TestRunnerState.passed += 1')
        print(f'                print("  [PASS] {cls_name}.{m_name}")')
        print(f'            }} else {{')
        print(f'                TestRunnerState.failed += 1')
        print(f'                print("  [FAIL] {cls_name}.{m_name}")')
        print(f'                for f in TestRunnerState.failures {{ print("    -> \\(f)") }}')
        print(f'            }}')
        print(f'        }} catch {{')
        print(f'            TestRunnerState.failed += 1')
        print(f'            print("  [ERROR] {cls_name}.{m_name}: \\(error)")')
        print(f'        }}')
print('        print("\\n=== Test Summary: \\(TestRunnerState.passed)/\\(total) passed, \\(TestRunnerState.failed) failed ===")')
print('        if TestRunnerState.failed > 0 { exit(1) }')
print("    }")
print("}")
PYEOF

swiftc -Onone -swift-version 5 -sdk "${SDK_PATH}" -target "${ARCH}-apple-macosx14.0" \
    -I "${BUILD_TMP}" -L "${BUILD_TMP}" -lPicPickerCore -lXCTest \
    -Xlinker -rpath -Xlinker "${BUILD_TMP}" \
    -o "${BUILD_TMP}/PicPickerTests" \
    Tests/PicPickerCoreTests/*.swift \
    "${BUILD_TMP}/TestMain.swift"

"${BUILD_TMP}/PicPickerTests"
