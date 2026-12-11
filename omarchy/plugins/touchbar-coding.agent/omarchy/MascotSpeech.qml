import QtQuick
import QtTextToSpeech
import Quickshell.Io

Item {
    id: playback

    property var _request: null
    property bool _starting: false
    property bool failed: false
    readonly property bool speaking: _request !== null || _starting || speech.state === TextToSpeech.Speaking
        || speech.state === TextToSpeech.Synthesizing
    readonly property bool available: true

    readonly property var profiles: ({
        codex: { voice: "kal16", pitch: -0.07, rate: -0.10 },
        claude: { voice: "slt", pitch: -0.04, rate: -0.10 },
        gemini: { voice: "slt", pitch: 0.06, rate: -0.04 },
        t3: { voice: "kal16", pitch: 0.04, rate: -0.04 }
    })

    function speak(phrase, agent) {
        failed = false
        _request = { phrase: phrase, agent: agent }
        neuralVoice.command = ["python3", decodeURIComponent(Qt.resolvedUrl("assistant-voice.py")
            .toString().replace(/^file:\/\//, "")), agent, phrase]
        startup.start()
        neuralVoice.running = true
    }

    function finishNeuralVoice(success) {
        const request = _request
        if (request && !success) speakWithFlite(request)
        _request = null
    }

    function speakWithFlite(request) {
        const profile = profiles[request.agent]
        if (!profile || speech.state !== TextToSpeech.Ready) {
            failed = true
            return
        }
        const selectedVoice = speech.availableVoices().find(entry => entry.name === profile.voice)
        if (selectedVoice) speech.voice = selectedVoice
        speech.pitch = profile.pitch
        speech.rate = profile.rate
        // Flite reports Speaking asynchronously. Reserve playback immediately.
        _starting = true
        speech.say(request.phrase)
    }

    Timer {
        id: startup
        interval: 2000
        onTriggered: {
            neuralVoice.running = false
            playback.finishNeuralVoice(false)
        }
    }

    Process {
        id: neuralVoice
        onStarted: startup.stop()
        onExited: (code, status) => playback.finishNeuralVoice(code === 0)
    }

    TextToSpeech {
        id: speech
        engine: "flite"
        onStateChanged: state => {
            if (state !== TextToSpeech.Ready) playback._starting = false
        }
        onErrorOccurred: {
            playback.failed = true
            playback._starting = false
        }
    }
}
