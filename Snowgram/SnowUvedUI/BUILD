load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowUvedUI",
    module_name = "SnowUvedUI",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Snowgram/SnowUved:SnowUved",
        "//Snowgram/SnowSkr:SnowSkr",
        "//Snowgram/SnowZamok:SnowZamok",
        "//Snowgram/SnowSettings:SnowSettings",
        "//Snowgram/SnowStrings:SnowStrings",
        "//submodules/SSignalKit/SwiftSignalKit:SwiftSignalKit",
        "//submodules/Display:Display",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/AccountContext:AccountContext",
        "//submodules/LocalizedPeerData:LocalizedPeerData",
    ],
    visibility = [
        "//visibility:public",
    ],
)
