import XCTest
@testable import SwitchyWatcherCore

final class MatchingTests: XCTestCase {
    private func profile(_ id: String) -> AppProfile {
        profiles.first { $0.id == id }!
    }

    private func inCall(_ id: String, buttons: [String], tree: [String]? = nil) -> Bool {
        CallMatching.looksInCall(
            buttonLabels: buttons,
            treeLabels: tree ?? buttons,
            profile: profile(id)
        )
    }

    func testSendDoesNotMatchEnd() {
        XCTAssertFalse(CallMatching.label("Send", matches: "end"))
        XCTAssertFalse(CallMatching.label("Calendar", matches: "end"))
        XCTAssertTrue(CallMatching.label("End", matches: "end"))
        XCTAssertTrue(CallMatching.label("End call", matches: "end"))
        XCTAssertTrue(CallMatching.label("End call", matches: "end call"))
    }

    func testIdleWhatsAppChatIsNotACall() {
        let buttons = [
            "Start video call with Alice",
            "Start voice call with Alice",
            "Send",
            "Attach",
        ]
        let tree = ["WhatsApp", "Alice"] + buttons
        XCTAssertFalse(inCall("whatsapp", buttons: buttons, tree: tree))
        XCTAssertFalse(CallMatching.looksCameraOff(buttons))
        XCTAssertFalse(CallMatching.looksMuted(buttons))
        XCTAssertTrue(CallMatching.isCallInitiationLabel("Start video call with Alice"))
        XCTAssertTrue(CallMatching.isCallInitiationLabel("Start voice call with Alice"))
    }

    func testActiveWhatsAppCallUsesLeaveAndMuteLabels() {
        let live = ["leave call", "mute off"]
        XCTAssertTrue(inCall("whatsapp", buttons: live, tree: ["WhatsApp"] + live))
        XCTAssertFalse(CallMatching.looksMuted(live))
        XCTAssertTrue(CallMatching.isMuteMicLabel("mute off"))
        XCTAssertFalse(CallMatching.isMuteMicLabel("mute on"))

        let muted = ["leave call", "mute on"]
        XCTAssertTrue(inCall("whatsapp", buttons: muted, tree: ["WhatsApp"] + muted))
        XCTAssertTrue(CallMatching.looksMuted(muted))
    }

    func testWhatsAppEndCallControlsStillCount() {
        let buttons = ["End call", "Mute", "Turn off camera"]
        XCTAssertTrue(inCall("whatsapp", buttons: buttons, tree: ["WhatsApp", "Call"] + buttons))
        XCTAssertFalse(CallMatching.looksCameraOff(buttons))

        let cameraOff = ["End call", "Unmute", "Turn on camera"]
        XCTAssertTrue(inCall("whatsapp", buttons: cameraOff, tree: ["WhatsApp"] + cameraOff))
        XCTAssertTrue(CallMatching.looksMuted(cameraOff))
        XCTAssertTrue(CallMatching.looksCameraOff(cameraOff))
    }

    func testIdleTelegramChatIsNotACall() {
        let buttons = ["Call", "Video", "Unmute", "Send"]
        let tree = ["Telegram", "Alice"] + buttons
        XCTAssertFalse(inCall("telegram", buttons: buttons, tree: tree))
        XCTAssertTrue(CallMatching.isCallInitiationLabel("Call"))
        XCTAssertTrue(CallMatching.isCallInitiationLabel("Video"))
    }

    func testActiveTelegramCall() {
        let buttons = ["End Call", "Mute", "Camera"]
        XCTAssertTrue(inCall("telegram", buttons: buttons, tree: ["Telegram"] + buttons))
        XCTAssertFalse(CallMatching.looksMuted(buttons))
    }

    func testIdleDiscordChatIsNotACall() {
        let buttons = ["Start Voice Call", "Start Video Call", "Send Message"]
        XCTAssertFalse(inCall("discord", buttons: buttons, tree: ["Discord"] + buttons))
        XCTAssertFalse(CallMatching.looksCameraOff(buttons))
    }

    func testActiveDiscordVoice() {
        let buttons = ["Disconnect", "Mute", "Turn on your camera"]
        XCTAssertTrue(inCall("discord", buttons: buttons, tree: ["Voice connected"] + buttons))
        XCTAssertTrue(CallMatching.looksCameraOff(buttons))
    }

    func testZoomPrejoinIsNotACall() {
        let buttons = ["Join", "Mute", "Start Video"]
        XCTAssertFalse(inCall("zoom", buttons: buttons, tree: ["Zoom"] + buttons))
        XCTAssertTrue(CallMatching.looksCameraOff(buttons))
    }

    func testActiveZoomMeeting() {
        let buttons = ["Leave", "Mute", "Stop Video"]
        XCTAssertTrue(inCall("zoom", buttons: buttons, tree: ["Zoom Meeting"] + buttons))
        XCTAssertFalse(CallMatching.looksCameraOff(buttons))

        let cameraOff = ["Leave", "Unmute", "Start Video"]
        XCTAssertTrue(inCall("zoom", buttons: cameraOff, tree: ["Zoom Meeting"] + cameraOff))
        XCTAssertTrue(CallMatching.looksMuted(cameraOff))
        XCTAssertTrue(CallMatching.looksCameraOff(cameraOff))
    }

    func testIdleTeamsChatIsNotACall() {
        let buttons = ["Video call", "Audio call", "Send"]
        XCTAssertFalse(inCall("teams", buttons: buttons, tree: ["Microsoft Teams"] + buttons))
    }

    func testActiveTeamsCall() {
        let buttons = ["Leave", "Mute", "Camera"]
        XCTAssertTrue(inCall("teams", buttons: buttons, tree: ["Microsoft Teams"] + buttons))
    }

    func testSlackLeaveChannelIsNotAHuddle() {
        let buttons = ["Leave channel", "Mute channel"]
        XCTAssertFalse(inCall("slack", buttons: buttons, tree: ["Slack"] + buttons))
        XCTAssertFalse(CallMatching.isHangupLabel("Leave channel"))
    }

    func testActiveSlackHuddle() {
        let buttons = ["Leave", "Mute"]
        XCTAssertTrue(inCall("slack", buttons: buttons, tree: ["Huddle"] + buttons))

        let modern = ["Leave huddle", "Mute microphone", "Turn off camera"]
        XCTAssertTrue(inCall("slack", buttons: modern, tree: ["Slack"] + modern))
        XCTAssertFalse(CallMatching.looksMuted(modern))
        XCTAssertFalse(CallMatching.looksCameraOff(modern))

        let muted = ["Leave", "Unmute microphone", "Turn on camera"]
        XCTAssertTrue(CallMatching.looksMuted(muted))
        XCTAssertTrue(CallMatching.looksCameraOff(muted))
    }

    func testSlackHuddleButtonsUseExactLabels() {
        XCTAssertTrue(CallMatching.slackLabel("Mute microphone", matches: CallMatching.slackHuddleMicMuteNames))
        XCTAssertTrue(CallMatching.slackLabel("Mute microphone (⌘⇧Space)", matches: CallMatching.slackHuddleMicMuteNames))
        XCTAssertFalse(CallMatching.slackLabel("Unmute microphone", matches: CallMatching.slackHuddleMicMuteNames))
        XCTAssertTrue(CallMatching.slackLabel("Unmute microphone", matches: CallMatching.slackHuddleMicToggleNames))
        XCTAssertTrue(CallMatching.slackLabel("Turn on camera", matches: CallMatching.slackHuddleCameraToggleNames))
        XCTAssertTrue(CallMatching.slackLabel("Turn off camera", matches: CallMatching.slackHuddleCameraOffNames))
        XCTAssertFalse(CallMatching.slackLabel("Turn on camera", matches: CallMatching.slackHuddleCameraOffNames))
        XCTAssertFalse(CallMatching.slackLabel("Record video clip", matches: CallMatching.slackHuddleCameraToggleNames))
        XCTAssertFalse(CallMatching.slackLabel("Record video clip", matches: CallMatching.slackHuddleCameraOffNames))
        XCTAssertTrue(CallMatching.slackLabel("Leave", matches: CallMatching.slackHuddleLeaveNames))
        XCTAssertTrue(CallMatching.slackLabel("Leave huddle", matches: CallMatching.slackHuddleLeaveNames))
        XCTAssertFalse(CallMatching.slackLabel("Leave channel", matches: CallMatching.slackHuddleLeaveNames))
        XCTAssertFalse(CallMatching.label("Record video clip", matches: "turn on camera"))
        XCTAssertTrue(CallMatching.label("Record video clip", matches: "video"))
    }

    func testSlackHuddleSurfaceDetection() {
        XCTAssertTrue(
            CallMatching.isSlackHuddleSurface(
                buttonLabels: ["Mute microphone", "Turn on camera", "Leave"]
            )
        )
        XCTAssertTrue(
            CallMatching.isSlackHuddleSurface(buttonLabels: ["Leave", "Mute"])
        )
        XCTAssertFalse(
            CallMatching.isSlackHuddleSurface(
                buttonLabels: ["Record video clip", "Leave channel", "Mute channel"]
            )
        )
        XCTAssertFalse(
            CallMatching.isSlackHuddleSurface(
                buttonLabels: ["Record video clip", "Leave channel"]
            )
        )
        XCTAssertTrue(
            CallMatching.isSlackHuddleSurface(buttonLabels: ["Leave", "Mute microphone"])
        )
    }

    func testFaceTimeEndButton() {
        XCTAssertTrue(inCall("facetime", buttons: ["End", "Mute"], tree: ["FaceTime", "End", "Mute"]))
        XCTAssertFalse(inCall("facetime", buttons: ["New Call"], tree: ["FaceTime", "New Call"]))
    }

    func testMuteMicIgnoresNotificationMute() {
        XCTAssertTrue(CallMatching.isMuteMicLabel("Mute"))
        XCTAssertTrue(CallMatching.isMuteMicLabel("Mute (⌘D)"))
        XCTAssertTrue(CallMatching.isMuteMicLabel("Mute mic"))
        XCTAssertFalse(CallMatching.isMuteMicLabel("Unmute"))
        XCTAssertFalse(CallMatching.isMuteMicLabel("Mute notifications"))
        XCTAssertFalse(CallMatching.isMuteMicLabel("Mute all"))
    }

    func testCameraPressSkipsStartVideoCall() {
        XCTAssertTrue(CallMatching.isCallStartingLabel("Start video call with Alice"))
        XCTAssertFalse(CallMatching.isCallStartingLabel("Start Video"))
        XCTAssertFalse(CallMatching.isCallStartingLabel("Video"))
        XCTAssertEqual(
            CallMatching.matchingButtonLabel(
                in: ["Start video call with Alice", "Start Video"],
                needles: ["start video", "video"]
            ),
            "Start Video"
        )
    }
}
