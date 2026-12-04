load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowPrz",
    module_name = "SnowPrz",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Snowgram/SnowSettings:SnowSettings",
        "//Snowgram/SnowStorage:SnowStorage",
    ],
    visibility = [
        "//visibility:public",
    ],
)
