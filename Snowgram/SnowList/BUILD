load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowList",
    module_name = "SnowList",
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
    ],
    visibility = [
        "//visibility:public",
    ],
)
