import 'dart:async';
import 'dart:developer' as developer; 
import 'dart:math';
import 'dart:io';


import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'package:sensors_plus/sensors_plus.dart';   
import 'package:location/location.dart';           
import 'package:provider/provider.dart';           
import 'package:just_audio/just_audio.dart';       
import 'package:permission_handler/permission_handler.dart'; 
void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(primarySwatch: Colors.blue),
      home: const MyHomePage(title: 'Recorder Demo'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  final String title;
  const MyHomePage({super.key, required this.title});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class RecordingInfo {
  final String path;
  final String location;
  final double intensity;

  RecordingInfo(this.path, this.location, this.intensity);
}

class _MyHomePageState extends State<MyHomePage> {
  bool permissionGranted = false;
  final player = AudioPlayer();
  final record = AudioRecorder();
  Duration? currentDuration;
  String? currentFilePath;
  int recordCount = 0;
  bool isRecording = false;
  List<RecordingInfo> recordingsInfo = [];

  StreamSubscription? _accelSub;
  final List<double> _motionValues = [];
  double recordMotionIntensity = 0.0;

  StreamSubscription<LocationData>? _locSub;
  String currentLocation = '';

  Future<List<FileSystemEntity>> _getRecordings() async {
    var dir = await getApplicationDocumentsDirectory();
    return dir.listSync().where((f) => f.path.endsWith('.m4a')).toList();
  }

  @override
 void initState() {
    super.initState();
    _checkPermissions();

    player.durationStream.listen((d) {
      setState(() {
        currentDuration = d;
      });
    });
  }

  @override
  void dispose() {
    record.dispose();
    player.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
     if (permissionGranted) {
      var dir = await getApplicationDocumentsDirectory();
      var filePath = '${dir.path}/recording${++recordCount}.m4a';
      await record.start(RecordConfig(), path: filePath);

      _accelSub = accelerometerEventStream().listen((event) {
      final magnitude = sqrt(event.x * event.x +
                             event.y * event.y +
                             event.z * event.z);
      final minusGravity = (magnitude - 9.81).abs();
      _motionValues.add(minusGravity);
      });

      _locSub = Location().onLocationChanged.listen((loc) {
        currentLocation = '${loc.latitude}, ${loc.longitude}';
      });

      setState(() {
        isRecording = true;
      });
    }
  }

  Future<void> _stopRecording() async {
    await record.stop();
    _accelSub?.cancel();
    _locSub?.cancel();

    if (_motionValues.isNotEmpty) {
    recordMotionIntensity =
        _motionValues.reduce((a, b) => a + b) / _motionValues.length;
    }

    developer.log("Average motion intensity: $recordMotionIntensity");
    developer.log("Location: $currentLocation");

    var dir = await getApplicationDocumentsDirectory();
    var filePath = '${dir.path}/recording$recordCount.m4a';
    recordingsInfo.add(RecordingInfo(filePath, currentLocation, recordMotionIntensity));

    setState(() {
      isRecording = false;
      _motionValues.clear();
    });
  }

  Future<void> _deleteAllRecordings() async {
  var dir = await getApplicationDocumentsDirectory();
  var files = dir.listSync().where((f) => f.path.endsWith('.m4a'));
  for (var f in files) {
    await File(f.path).delete();
  }
  developer.log("Deleted all recordings");
  setState(() {}); 
}


@override
Widget build(BuildContext context) {
  return Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: Column(
      children: [
        Align(
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              OutlinedButton(
                onPressed: isRecording ? _stopRecording : _startRecording,
                child: Text(isRecording ? 'Stop Recording ⏹' : 'Start Recording ▶'),
              ),
              OutlinedButton(
                onPressed: _deleteAllRecordings,
                child: const Text('Clear Recordings 🗑'),
              ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<FileSystemEntity>>(
            future: _getRecordings(),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const CircularProgressIndicator();
              final files = snapshot.data!;
              return ListView.builder(
                itemCount: files.length,
                itemBuilder: (context, index) {
                  final file = files[index];
                  final name = file.path.split('/').last;
                  return ListTile(
                    title: Text(name),
                    subtitle: Builder(
                      builder: (context) {
                        final info = recordingsInfo.firstWhere(
                          (r) => r.path == file.path,
                          orElse: () => RecordingInfo(file.path, "Unknown", 0.0),
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("(${info.location})"),
                            Text("Motion Intensity: ${info.intensity.toStringAsFixed(2)}"),
                          ],
                        );
                      },
                    ),
                    trailing: IconButton(
                      icon: Icon(
                        currentFilePath == file.path ? Icons.stop : Icons.play_arrow,
                      ),
                      onPressed: () async {
                        try {
                          if (currentFilePath == file.path) {
                            await player.stop();
                            setState(() {
                              currentFilePath = null;
                              currentDuration = null;
                            });
                          } else {
                            await player.setFilePath(file.path);
                            setState(() {
                              currentFilePath = file.path;
                            });
                            await player.play();
                          }
                        } catch (e) {
                          developer.log("Playback error: $e");
                        }
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}

  Future<void> _checkPermissions() async {
    if (!await record.hasPermission()) return;
    permissionGranted = true;
  }
}
