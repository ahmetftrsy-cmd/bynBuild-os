import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../l10n/app_strings.dart';
import '../models/vault_models.dart';
import '../services/database_service.dart';

class MediaViewerScreen extends StatefulWidget {
  final VaultItem item;
  final AppStrings strings;

  const MediaViewerScreen({super.key, required this.item, required this.strings});

  @override
  State<MediaViewerScreen> createState() => _MediaViewerScreenState();
}

class _MediaViewerScreenState extends State<MediaViewerScreen> {
  String? _fullPath;
  VideoPlayerController? _videoController;
  AudioPlayer? _audioPlayer;
  bool _isPlaying = false;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initMedia();
  }

  Future<void> _initMedia() async {
    if (widget.item.filePath == null) return;
    final full = await DatabaseService.instance.getFullFilePath(widget.item.filePath!);
    _fullPath = full;

    if (widget.item.itemType == 'video') {
      _videoController = VideoPlayerController.file(File(full));
      await _videoController!.initialize();
      _videoController!.addListener(() {
        if (mounted) {
          setState(() {
            _isPlaying = _videoController!.value.isPlaying;
            _duration = _videoController!.value.duration;
            _position = _videoController!.value.position;
          });
        }
      });
      await _videoController!.play();
    } else if (widget.item.itemType == 'audio') {
      _audioPlayer = AudioPlayer();
      _audioPlayer!.onDurationChanged.listen((d) {
        if (mounted) setState(() => _duration = d);
      });
      _audioPlayer!.onPositionChanged.listen((p) {
        if (mounted) setState(() => _position = p);
      });
      _audioPlayer!.onPlayerStateChanged.listen((s) {
        if (mounted) setState(() => _isPlaying = s == PlayerState.playing);
      });
      await _audioPlayer!.play(DeviceFileSource(full));
    }

    if (mounted) {
      setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _videoController?.dispose();
    _audioPlayer?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black87,
        foregroundColor: Colors.white,
        title: Text(widget.item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      body: _loading || _fullPath == null
          ? const Center(child: CircularProgressIndicator())
          : _buildBody(),
    );
  }

  Widget _buildBody() {
    if (widget.item.itemType == 'image') {
      return Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 5.0,
          child: Image.file(File(_fullPath!), fit: BoxFit.contain),
        ),
      );
    }

    if (widget.item.itemType == 'video' && _videoController != null) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: Center(
              child: AspectRatio(
                aspectRatio: _videoController!.value.aspectRatio,
                child: VideoPlayer(_videoController!),
              ),
            ),
          ),
          _buildControls(
            onToggle: () {
              _isPlaying ? _videoController!.pause() : _videoController!.play();
            },
            onSeek: (val) {
              _videoController!.seekTo(Duration(milliseconds: val.toInt()));
            },
          ),
        ],
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.audiotrack_rounded, size: 100, color: Colors.white70),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            widget.item.title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 32),
        _buildControls(
          onToggle: () {
            _isPlaying ? _audioPlayer?.pause() : _audioPlayer?.resume();
          },
          onSeek: (val) {
            _audioPlayer?.seek(Duration(milliseconds: val.toInt()));
          },
        ),
      ],
    );
  }

  Widget _buildControls({required VoidCallback onToggle, required ValueChanged<double> onSeek}) {
    final maxMs = _duration.inMilliseconds > 0 ? _duration.inMilliseconds.toDouble() : 1.0;
    final posMs = _position.inMilliseconds.clamp(0, maxMs.toInt()).toDouble();
    return Container(
      color: Colors.black87,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(
          children: [
            Slider(
              value: posMs,
              max: maxMs,
              onChanged: onSeek,
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_fmt(_position), style: const TextStyle(color: Colors.white70)),
                IconButton(
                  iconSize: 42,
                  color: Colors.white,
                  icon: Icon(_isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled),
                  onPressed: onToggle,
                ),
                Text(_fmt(_duration), style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
