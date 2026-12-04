load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# Telegram/BUILD: ego v strings = [] prilozheniya, kak AppStringResources
filegroup(
    name = "SnowStringResources",
    srcs = glob(["Strings/*.lproj/Snowgram.strings"]),
    visibility = [
        "//visibility:public",
    ],
)

swift_library(
    name = "SnowStrings",
    module_name = "SnowStrings",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//submodules/AppBundle:AppBundle",
        "//Snowgram/SnowStorage:SnowStorage",
    ],
    visibility = [
        "//visibility:public",
    ],
)
