load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowMuz",
    module_name = "SnowMuz",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Snowgram/SnowSettings:SnowSettings",
    ],
    visibility = [
        "//visibility:public",
    ],
)
