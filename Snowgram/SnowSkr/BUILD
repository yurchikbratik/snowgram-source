load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowSkr",
    module_name = "SnowSkr",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Snowgram/SnowStorage:SnowStorage",
    ],
    visibility = [
        "//visibility:public",
    ],
)
