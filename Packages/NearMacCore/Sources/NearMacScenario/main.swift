import Foundation

@main
enum NearMacScenarioMain {
    static func main() async {
        do {
            try await run(arguments: Array(CommandLine.arguments.dropFirst()))
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(2)
        }
    }

    static func run(arguments: [String]) async throws {
        guard let command = arguments.first else {
            throw ScenarioError.usage
        }
        switch command {
        case "list":
            for name in ScenarioCatalog.names {
                print(name)
            }
        case "run":
            guard arguments.count >= 2 else { throw ScenarioError.usage }
            let name = arguments[1]
            let evidence = flagValue("--evidence", in: arguments)
            let report = try await ScenarioCatalog.run(name)
            try JSONOutput.printJSON(report)
            if let evidence {
                try JSONOutput.write(report, to: evidence)
            }
            if !report.ok {
                exit(1)
            }
        case "run-all":
            let directory = flagValue("--evidence-dir", in: arguments)
            var failed: [String] = []
            var ran: [String] = []
            for name in ScenarioCatalog.names {
                let report = try await ScenarioCatalog.run(name)
                ran.append(name)
                if let directory {
                    let path = URL(fileURLWithPath: directory).appendingPathComponent("\(name).json").path
                    try JSONOutput.write(report, to: path)
                }
                if report.ok {
                    print("PASS \(name)")
                } else {
                    failed.append(name)
                    print("FAIL \(name)")
                    for failure in report.failures {
                        print("  - \(failure)")
                    }
                }
            }
            let summary = ScenarioSummary(ok: failed.isEmpty, ran: ran, failed: failed)
            try JSONOutput.printJSON(summary)
            if let directory {
                let path = URL(fileURLWithPath: directory).appendingPathComponent("summary.json").path
                try JSONOutput.write(summary, to: path)
            }
            if !failed.isEmpty {
                exit(1)
            }
        default:
            throw ScenarioError.usage
        }
    }

    static func flagValue(_ flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }
}
