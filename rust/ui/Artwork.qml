import QtQuick
import QtMultimedia

Item {
    id: art
    signal startedVideo
    signal finished
    signal failed(string description)
    property bool renderActive: visible
    property var media: ({})
    property string file: media?.image || ""
    function testedBuffers(){return mediaLoader.item?.player?native.bufferCount(mediaLoader.item.player):0}
    property bool video: /\.(mp4|webm|mkv|mov)$/i.test(file)
    property real rate: 1
    property real gain: 0
    property bool repeatMedia: true
    property int cols: Math.max(1, media?.spriteColumns || 1)
    property int rows: Math.max(1, media?.spriteRows || 1)
    property int frame: 0
    property var mirror: null
    readonly property var videoSink: video ? mediaLoader.item?.videoSink ?? null : null
    readonly property int imageFrame: !video && cols * rows === 1 ? mediaLoader.item?.currentFrame ?? 0 : 0
    clip: true
    onFileChanged: frame = 0
    Loader {
        id:mediaLoader
        anchors.fill: parent
        active: art.renderActive && art.file !== ""
        sourceComponent: art.video ? (art.mirror ? mirroredFilm : film) : (art.cols * art.rows > 1 ? sprite : still)
    }
    Component {
        id: still
        AnimatedImage {
            source: native.url(art.file)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: !!art.mirror || frameCount <= 1
            sourceSize.width: Math.max(128, Math.ceil(art.width * Screen.devicePixelRatio * 1.2))
            speed: art.rate
            paused: !!art.mirror
            Binding on currentFrame {
                when: !!art.mirror
                value: art.mirror?.imageFrame ?? 0
            }
            onCurrentFrameChanged: if (!art.mirror && !art.repeatMedia && frameCount > 1 && currentFrame === frameCount - 1)
                paused = true
        }
    }
    Component {
        id: sprite
        Item {
            Image {
                id: sheet
                source: native.url(art.file)
                width: parent.width * art.cols
                height: parent.height * art.rows
                x: -parent.width * (art.frame % art.cols)
                y: -parent.height * Math.floor(art.frame / art.cols)
            }
            Timer {
                running: !art.mirror
                repeat: true
                interval: Math.max(16, (art.media.frameDurationMs || 100) / art.rate)
                onTriggered: {
                    if (art.repeatMedia || art.frame + 1 < art.cols * art.rows)
                        art.frame = (art.frame + 1) % (art.cols * art.rows);
                }
            }
        }
    }
    Component {
        id: mirroredFilm
        VideoOutput {
            property var sourceSink: art.mirror?.videoSink ?? null
            onSourceSinkChanged: if (sourceSink) native.mirrorVideo(sourceSink, videoSink)
        }
    }
    Component {
        id: film
        VideoOutput {
            id: screen
            property alias player: movie
            MediaPlayer {
                id:movie
                property bool amplified:false
                Component.onCompleted:{
                    amplified=native.amplify(movie,art.gain,art.rate)
                    play()
                }
                onPlayingChanged:if(movie.playing)art.startedVideo()
                onMediaStatusChanged: if (mediaStatus === MediaPlayer.EndOfMedia)
                    art.finished()
                onErrorOccurred: (err, msg) => art.failed(msg)
                source: native.url(art.file)
                autoPlay: false
                videoOutput: screen
                audioOutput: AudioOutput {
                    volume: movie.amplified||checking?0:Math.min(1,art.gain)
                }
                playbackRate: art.rate
                loops: art.repeatMedia ? MediaPlayer.Infinite : 1
            }
        }
    }
}
