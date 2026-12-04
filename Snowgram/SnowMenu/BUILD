load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowMenu",
    module_name = "SnowMenu",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Snowgram/SnowSettings:SnowSettings",
        "//Snowgram/SnowStorage:SnowStorage",
        "//Snowgram/SnowStrings:SnowStrings",
        "//submodules/TelegramCore:TelegramCore",
    ],
    visibility = [
        "//visibility:public",
    ],
)
