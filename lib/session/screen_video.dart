// libwebrtc derives the sender's initial bandwidth estimate from the remote
// codec parameters. Leave congestion control and receiver limits intact.
String screenVideoAnswer(String sdp, int startKbps) {
  final newline = sdp.contains('\r\n') ? '\r\n' : '\n';
  final lines = sdp.split(newline);
  final codec = RegExp(
    r'^a=rtpmap:(\d+) (VP8|VP9|H264|H265|AV1)/90000$',
    caseSensitive: false,
  );
  for (var i = 0; i < lines.length; i++) {
    if (!lines[i].startsWith('m=video ') || lines[i].startsWith('m=video 0 ')) {
      continue;
    }
    var end = i + 1;
    while (end < lines.length && !lines[end].startsWith('m=')) {
      end++;
    }
    for (var j = i + 1; j < end; j++) {
      final id = codec.firstMatch(lines[j])?.group(1);
      if (id == null) continue;
      final prefix = 'a=fmtp:$id ';
      final hint = 'x-google-start-bitrate=$startKbps';
      final index = lines.indexWhere((line) => line.startsWith(prefix), i + 1);
      if (index < 0 || index >= end) {
        lines[j] += '$newline$prefix$hint';
      } else if (!lines[index].toLowerCase().contains(
        'x-google-start-bitrate=',
      )) {
        lines[index] += ';$hint';
      }
    }
    i = end - 1;
  }
  return lines.join(newline);
}
