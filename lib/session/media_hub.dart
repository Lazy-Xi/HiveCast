import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/android_platform.dart';
import '../core/protocol.dart';
import 'screen_video.dart';

// dart_webrtc wraps DOMExceptions in a string. Only classify picker errors,
// never failures while rendering or publishing an acquired stream.
bool isDisplayPickerCancellation(Object error) {
  final message = error.toString().replaceFirst(
    RegExp(r'^Unable to getDisplayMedia:\s*'),
    '',
  );
  if (RegExp(r'^(NotAllowedError|PermissionDeniedError)(:|$)')
      .hasMatch(message)) {
    return !RegExp(
      r'policy|denied by system|system permission|operating system',
      caseSensitive: false,
    ).hasMatch(message);
  }
  return RegExp(
    r'^AbortError:.*\b(cancelled|canceled|dismissed)\b',
    caseSensitive: false,
  ).hasMatch(message);
}

enum ShareQuality {
  smooth('流畅', '720p · 15 fps', 1280, 720, 15, 2000),
  balanced('均衡', '1080p · 24 fps', 1920, 1080, 24, 5000),
  sharp('清晰', '1080p · 30 fps', 1920, 1080, 30, 8000);

  const ShareQuality(
    this.label,
    this.detail,
    this.width,
    this.height,
    this.fps,
    this.startKbps,
  );
  final String label, detail;
  final int width, height, fps, startKbps;
}

class _Link {
  _Link(this.peer, this.publisher, this.other, this.generation);
  final RTCPeerConnection peer;
  final String publisher, other, generation;
  final List<RTCIceCandidate> pending = [];
  bool remoteReady = false;
  bool receivedFrame = false;
  Timer? watchdog;
  RTCVideoRenderer? renderer;
  MediaStream? remoteStream;
  Future<void> close() async {
    watchdog?.cancel();
    peer.onIceCandidate = null;
    peer.onTrack = null;
    peer.onConnectionState = null;
    await peer.close();
    renderer?.srcObject = null;
    await renderer?.dispose();
    // Remote streams belong to the peer connection and are freed by close().
    remoteStream = null;
  }
}

class MediaHub {
  MediaHub({
    required this.selfId,
    required this.send,
    required this.changed,
    required this.onCaptureEnded,
  });
  String selfId;
  final void Function(Map<String, dynamic>) send;
  final void Function() changed;
  final void Function() onCaptureEnded;
  final Map<String, _Link> _links = {};
  final Map<(String, String), String> errors = {};
  MediaStream? localStream;
  RTCVideoRenderer? localRenderer;
  String generation = '';
  bool _closed = false;
  bool get sharing => localStream != null;

  RTCVideoRenderer? rendererFor(String id) =>
      id == selfId ? localRenderer : _links['$id:$selfId']?.renderer;

  bool hasFrame(String id) =>
      id == selfId ? sharing : _links['$id:$selfId']?.receivedFrame == true;

  static const _window = MethodChannel('hivecast/window');
  String? _heldTrack;
  Timer? _windowWatch;

  // A destroyed window can stop producing frames without ending the track.
  void _watchWindow(String id) {
    _windowWatch = Timer.periodic(const Duration(milliseconds: 300), (
      timer,
    ) async {
      final alive = await _window.invokeMethod<bool>('isSharedWindowAlive', id);
      if (timer.isActive && alive == false && sharing) onCaptureEnded();
    });
  }

  Future<void> _releaseFrame() async {
    _windowWatch?.cancel();
    _windowWatch = null;
    final id = _heldTrack;
    _heldTrack = null;
    if (id != null) await _window.invokeMethod<bool>('windowFrameHold', [id]);
  }

  bool _projectionService = false;
  ShareQuality _quality = ShareQuality.balanced;

  Future<void> start(
    DesktopCapturerSource? source,
    ShareQuality quality,
  ) async {
    MediaStream? stream;
    RTCVideoRenderer? renderer;
    String? stoppedStream;
    try {
      if (!kIsWeb && Platform.isAndroid) {
        if (!await Helper.requestCapturePermission() || _closed) return;
        await androidPlatform.invokeMethod<void>('startProjectionService');
        _projectionService = true;
        androidPlatform.setMethodCallHandler((call) async {
          if (call.method == 'projectionStopped') {
            stoppedStream = call.arguments as String?;
            if (localStream != null && localStream!.id == stoppedStream) {
              onCaptureEnded();
            }
          }
        });
      }
      try {
        stream = await navigator.mediaDevices.getDisplayMedia({
          'audio': false,
          'video': {
            if (source != null) 'deviceId': {'exact': source.id},
            if (kIsWeb) ...{
              'width': {'ideal': quality.width},
              'height': {'ideal': quality.height},
              'frameRate': {'ideal': quality.fps},
            } else
              'mandatory': {
                'width': quality.width,
                'height': quality.height,
                'frameRate': quality.fps.toDouble(),
              },
          },
        });
      } catch (error) {
        if (kIsWeb && isDisplayPickerCancellation(error)) return;
        rethrow;
      }
      if (stream.getVideoTracks().isEmpty || _closed) {
        throw StateError('屏幕捕获未启动');
      }
      if (!kIsWeb && Platform.isWindows && source?.type == SourceType.Window) {
        final id = stream.getVideoTracks().first.id;
        if (id == null ||
            await _window.invokeMethod<bool>('windowFrameHold', [
                  id,
                  source!.id,
                ]) !=
                true) {
          throw StateError('请先还原窗口，再开始共享');
        }
        _heldTrack = id;
      }
      renderer = RTCVideoRenderer();
      await renderer.initialize();
      if (kDebugMode) {
        final preview = renderer;
        preview.onResize = () => debugPrint(
          'HiveCast preview ${preview.videoWidth}x${preview.videoHeight}',
        );
      }
      final firstFrame = Completer<void>();
      renderer.onFirstFrameRendered = () {
        if (!firstFrame.isCompleted) firstFrame.complete();
      };
      renderer.srcObject = stream;
      if (!kIsWeb) {
        await firstFrame.future.timeout(
          const Duration(seconds: 8),
          onTimeout: () => throw StateError('未收到屏幕画面，请确认桌面未锁定后重试'),
        );
      }
      renderer.onFirstFrameRendered = null;
      if (_closed) throw StateError('房间已断开');
      if (stoppedStream == stream.id) throw StateError('系统已停止录屏');
      _quality = quality;
      localStream = stream;
      localRenderer = renderer;
      generation = newId();
      stream.getVideoTracks().first.onEnded = onCaptureEnded;
      if (_heldTrack case final id?) _watchWindow(id);
      changed();
    } catch (_) {
      await _releaseFrame();
      for (final track in stream?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
      await stream?.dispose();
      await renderer?.dispose();
      await _stopProjectionService();
      rethrow;
    }
  }

  Future<void> _stopProjectionService() async {
    if (!_projectionService) return;
    _projectionService = false;
    androidPlatform.setMethodCallHandler(null);
    await androidPlatform.invokeMethod<void>('stopProjectionService');
  }

  Future<void> stop() async {
    final stream = localStream;
    localStream = null;
    generation = '';
    errors.removeWhere((route, _) => route.$1 == selfId);
    await _releaseFrame();
    for (final track in stream?.getTracks() ?? <MediaStreamTrack>[]) {
      track.onEnded = null;
      await track.stop();
    }
    localRenderer?.onResize = null;
    localRenderer?.srcObject = null;
    await localRenderer?.dispose();
    localRenderer = null;
    await stream?.dispose();
    await _stopProjectionService();
    final outgoing = _links.entries
        .where((e) => e.value.publisher == selfId)
        .toList();
    for (final entry in outgoing) {
      _links.remove(entry.key);
      await entry.value.close();
    }
    changed();
  }

  Future<void> sync(List<Member> members) async {
    if (_closed) return;
    final byId = {for (final m in members) m.id: m};
    errors.removeWhere(
      (route, _) => !byId.containsKey(route.$1) || !byId.containsKey(route.$2),
    );
    for (final entry in _links.entries.toList()) {
      final link = entry.value;
      final source = byId[link.publisher];
      if (!byId.containsKey(link.other) ||
          source == null ||
          !source.sharing ||
          source.generation != link.generation) {
        _links.remove(entry.key);
        errors.remove((
          link.publisher,
          link.publisher == selfId ? link.other : selfId,
        ));
        await link.close();
      }
    }
    if (sharing) {
      for (final m in members.where((m) => m.id != selfId)) {
        final key = '$selfId:${m.id}';
        if (_links.containsKey(key)) continue;
        try {
          final link = await _create(selfId, m.id, generation);
          for (final track in localStream!.getVideoTracks()) {
            final sender = await link.peer.addTrack(track, localStream!);
            // Desktop merges the preference into native parameters. Avoid
            // round-tripping immutable encoding fields through Dart.
            final params = !kIsWeb && Platform.isAndroid
                ? sender.parameters
                : RTCRtpParameters();
            params.degradationPreference =
                RTCDegradationPreference.MAINTAIN_RESOLUTION;
            if (kDebugMode) {
              debugPrint(
                'HiveCast adding viewer at '
                '${localRenderer?.videoWidth}x${localRenderer?.videoHeight}',
              );
            }
            if (!kIsWeb && Platform.isAndroid) {
              // Android captures at device resolution. Limit the outgoing video
              // while keeping the screen aspect ratio in both orientations.
              final width = localRenderer!.videoWidth;
              final height = localRenderer!.videoHeight;
              final scale = math.max(
                math.max(width, height) / _quality.width,
                math.min(width, height) / _quality.height,
              );
              for (final encoding in params.encodings ?? <RTCRtpEncoding>[]) {
                encoding.maxFramerate = _quality.fps;
                encoding.scaleResolutionDownBy = math.max(1.0, scale);
              }
            }
            try {
              if (!await sender.setParameters(params)) {
                debugPrint('HiveCast screen sender settings rejected');
              }
            } catch (error) {
              // Older backends may not support the degradation preference.
              debugPrint('HiveCast screen sender settings unavailable: $error');
            }
          }
          final offer = await link.peer.createOffer({
            'offerToReceiveAudio': false,
            'offerToReceiveVideo': false,
          });
          await link.peer.setLocalDescription(offer);
          _relay(link, 'offer', offer.toMap());
        } catch (_) {
          errors[(selfId, m.id)] = '无法建立发送连接，可停止后重新共享';
        }
      }
    }
    changed();
  }

  void _relay(_Link link, String kind, Map<String, dynamic> payload) {
    if (_closed) return;
    send({
      'type': 'relay',
      'to': link.other,
      'publisher': link.publisher,
      'generation': link.generation,
      'kind': kind,
      'payload': payload,
    });
  }

  Future<_Link> _create(String publisher, String other, String version) async {
    final pc = await createPeerConnection({
      'iceServers': <dynamic>[],
      'sdpSemantics': 'unified-plan',
    });
    if (_closed) {
      await pc.close();
      throw StateError('房间已关闭');
    }
    final link = _Link(pc, publisher, other, version);
    final receiver = publisher == selfId ? other : selfId;
    final route = (publisher, receiver);
    final key = '$publisher:$receiver';
    _links[key] = link;
    errors.remove(route);
    if (publisher != selfId) {
      final renderer = RTCVideoRenderer();
      await renderer.initialize();
      link.renderer = renderer;
      void received() {
        if (_closed || _links[key] != link || link.receivedFrame) return;
        link.receivedFrame = true;
        link.watchdog?.cancel();
        errors.remove(route);
        changed();
      }

      if (kIsWeb) {
        // Web renderers publish decoded dimensions when the video element is ready.
        renderer.addListener(() {
          if (renderer.videoWidth > 0 && renderer.videoHeight > 0) received();
        });
      } else {
        renderer.onFirstFrameRendered = received;
      }
      link.watchdog = Timer(const Duration(seconds: 20), () {
        if (_closed || _links[key] != link || link.receivedFrame) return;
        errors[route] = '未收到画面，请检查双方防火墙与网络，或重新加入';
        changed();
      });
      pc.onTrack = (event) {
        if (_closed || _links[key] != link || event.streams.isEmpty) return;
        link.remoteStream = event.streams.first;
        renderer.srcObject = event.streams.first;
        errors.remove(route);
        changed();
      };
    }
    pc.onIceCandidate = (candidate) {
      if (candidate.candidate?.isNotEmpty == true) {
        _relay(link, 'ice', candidate.toMap());
      }
    };
    pc.onConnectionState = (state) {
      if (_closed || _links[key] != link) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        errors[route] = '画面连接失败，请检查防火墙或重新加入房间';
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        errors[route] = '网络波动，正在等待画面连接恢复';
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        errors.remove(route);
      }
      changed();
    };
    return link;
  }

  Future<void> signal(Map<String, dynamic> data, List<Member> members) async {
    if (_closed) return;
    final from = data['from'] as String;
    final publisher = data['publisher'] as String;
    final version = data['generation'] as String;
    final source = members.where((m) => m.id == publisher).firstOrNull;
    if (source == null || !source.sharing || source.generation != version) {
      return;
    }
    final key = '$publisher:${publisher == selfId ? from : selfId}';
    var link = _links[key];
    if (link != null && link.generation != version) {
      _links.remove(key);
      await link.close();
      link = null;
    }
    final kind = data['kind'];
    final payload = Map<String, dynamic>.from(data['payload'] as Map);
    // ICE can be emitted while setLocalDescription is still completing.
    if (link == null &&
        publisher != selfId &&
        (kind == 'offer' || kind == 'ice')) {
      link = await _create(publisher, from, version);
    }
    if (link == null) return;
    if (kind == 'offer' || kind == 'answer') {
      final sdp = payload['sdp'] as String?;
      final type = payload['type'] as String?;
      final tuned = kind == 'answer' && publisher == selfId && sdp != null
          ? screenVideoAnswer(sdp, _quality.startKbps)
          : sdp;
      try {
        await link.peer.setRemoteDescription(
          RTCSessionDescription(tuned, type),
        );
      } catch (_) {
        if (tuned == sdp) rethrow;
        await link.peer.setRemoteDescription(RTCSessionDescription(sdp, type));
      }
      link.remoteReady = true;
      for (final candidate in link.pending) {
        await link.peer.addCandidate(candidate);
      }
      link.pending.clear();
      if (kind == 'offer') {
        final answer = await link.peer.createAnswer({
          'offerToReceiveAudio': false,
        });
        await link.peer.setLocalDescription(answer);
        _relay(link, 'answer', answer.toMap());
      }
    } else if (kind == 'ice') {
      final candidate = RTCIceCandidate(
        payload['candidate'] as String?,
        payload['sdpMid'] as String?,
        payload['sdpMLineIndex'] as int?,
      );
      if (link.remoteReady) {
        await link.peer.addCandidate(candidate);
      } else {
        link.pending.add(candidate);
      }
    }
  }

  Future<void> resetConnections() async {
    final links = _links.values.toList();
    _links.clear();
    errors.clear();
    await Future.wait(links.map((link) => link.close()));
  }

  Future<void> close() async {
    _closed = true;
    await stop();
    for (final link in _links.values.toList()) {
      await link.close();
    }
    _links.clear();
    errors.clear();
  }
}
