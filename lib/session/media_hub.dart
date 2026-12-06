import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../core/protocol.dart';

enum ShareQuality {
  smooth('流畅', '720p · 15 fps', 1280, 720, 15),
  balanced('均衡', '1080p · 24 fps', 1920, 1080, 24),
  sharp('清晰', '1080p · 30 fps', 1920, 1080, 30);

  const ShareQuality(
    this.label,
    this.detail,
    this.width,
    this.height,
    this.fps,
  );
  final String label, detail;
  final int width, height, fps;
}

class _Link {
  _Link(this.peer, this.publisher, this.other, this.generation);
  final RTCPeerConnection peer;
  final String publisher, other, generation;
  final List<RTCIceCandidate> pending = [];
  bool remoteReady = false;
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

  Future<void> start(DesktopCapturerSource source, ShareQuality quality) async {
    MediaStream? stream;
    RTCVideoRenderer? renderer;
    try {
      stream = await navigator.mediaDevices.getDisplayMedia({
        'audio': false,
        'video': {
          'deviceId': {'exact': source.id},
          'mandatory': {
            'width': quality.width,
            'height': quality.height,
            'frameRate': quality.fps.toDouble(),
          },
        },
      });
      if (stream.getVideoTracks().isEmpty || _closed) {
        throw StateError('屏幕捕获未启动');
      }
      renderer = RTCVideoRenderer();
      await renderer.initialize();
      final firstFrame = Completer<void>();
      renderer.onFirstFrameRendered = () {
        if (!firstFrame.isCompleted) firstFrame.complete();
      };
      renderer.srcObject = stream;
      await firstFrame.future.timeout(
        const Duration(seconds: 8),
        onTimeout: () => throw StateError('未收到屏幕画面，请确认桌面未锁定后重试'),
      );
      renderer.onFirstFrameRendered = null;
      if (_closed) throw StateError('房间已断开');
      localStream = stream;
      localRenderer = renderer;
      generation = newId();
      stream.getVideoTracks().first.onEnded = onCaptureEnded;
      changed();
    } catch (_) {
      for (final track in stream?.getTracks() ?? <MediaStreamTrack>[]) {
        await track.stop();
      }
      await stream?.dispose();
      await renderer?.dispose();
      rethrow;
    }
  }

  Future<void> stop() async {
    final stream = localStream;
    localStream = null;
    generation = '';
    errors.removeWhere((route, _) => route.$1 == selfId);
    for (final track in stream?.getTracks() ?? <MediaStreamTrack>[]) {
      track.onEnded = null;
      await track.stop();
    }
    localRenderer?.srcObject = null;
    await localRenderer?.dispose();
    localRenderer = null;
    await stream?.dispose();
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
            await link.peer.addTrack(track, localStream!);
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
      link.watchdog = Timer(const Duration(seconds: 20), () {
        if (_closed || _links[key] != link || renderer.videoWidth > 0) return;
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
      await link.peer.setRemoteDescription(
        RTCSessionDescription(
          payload['sdp'] as String?,
          payload['type'] as String?,
        ),
      );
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
