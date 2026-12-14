import 'package:flutter_test/flutter_test.dart';
import 'package:hivecast/session/screen_video.dart';

void main() {
  test('only active video codecs get a startup hint, once', () {
    for (final newline in ['\r\n', '\n']) {
      final answer = [
        'm=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99',
        'a=rtpmap:96 VP8/90000',
        'a=rtpmap:97 rtx/90000',
        'a=fmtp:97 apt=96',
        'a=rtpmap:98 H264/90000',
        'a=fmtp:98 packetization-mode=1;profile-level-id=42e01f',
        'a=rtpmap:99 VP9/90000',
        'a=fmtp:99 x-google-start-bitrate=900',
        'm=video 0 UDP/TLS/RTP/SAVPF 96',
        'a=rtpmap:96 VP8/90000',
        'a=fmtp:96 foo=1',
        'm=audio 9 UDP/TLS/RTP/SAVPF 111',
        'a=rtpmap:111 opus/48000/2',
        '',
      ].join(newline);
      final tuned = screenVideoAnswer(answer, 5000);
      expect(
        tuned,
        answer
            .replaceFirst(
              'VP8/90000',
              'VP8/90000${newline}a=fmtp:96 x-google-start-bitrate=5000',
            )
            .replaceFirst('42e01f', '42e01f;x-google-start-bitrate=5000'),
      );
      expect(screenVideoAnswer(tuned, 5000), tuned);
    }
  });
}
