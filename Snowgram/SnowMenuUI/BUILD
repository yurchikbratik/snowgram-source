load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "SnowMenuUI",
    module_name = "SnowMenuUI",
    srcs = glob([
        "Sources/**/*.swift",
    ]),
    copts = [
        "-warnings-as-errors",
    ],
    deps = [
        "//Snowgram/SnowMenu:SnowMenu",
        "//Snowgram/SnowSettings:SnowSettings",
        "//Snowgram/SnowStrings:SnowStrings",
        "//submodules/AsyncDisplayKit:AsyncDisplayKit",
        "//submodules/Display:Display",
        "//submodules/TelegramCore:TelegramCore",
        "//submodules/TelegramPresentationData:TelegramPresentationData",
        "//submodules/AccountContext:AccountContext",
        "//submodules/PresentationDataUtils:PresentationDataUtils",
        "//submodules/PromptUI:PromptUI",
        "//submodules/ChatPresentationInterfaceState:ChatPresentationInterfaceState",
        "//submodules/TelegramUI/Components/LegacyChatHeaderPanelComponent:LegacyChatHeaderPanelComponent",
    ],
    visibility = [
        "//visibility:public",
    ],
)
