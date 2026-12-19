import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

void main() { WidgetsFlutterBinding.ensureInitialized(); runApp(const ZelvoApp()); }

const accent = Color(0xFFFF3B5C);
const panel = Color(0xFF1B1D25);

class ZelvoApp extends StatelessWidget {
  const ZelvoApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Zelvo Video Editor',
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: false,
      scaffoldBackgroundColor: const Color(0xFF101116),
      colorScheme: const ColorScheme.dark(primary: accent, secondary: accent, surface: panel),
      sliderTheme: const SliderThemeData(activeTrackColor: accent, thumbColor: Colors.white, trackHeight: 3),
    ),
    home: const EditorScreen(),
  );
}

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});
  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  VideoPlayerController? video;
  String? videoPath, musicPath, musicName, exportPath;
  Duration duration = Duration.zero;
  double start = 0, end = 1, musicVolume = .65;
  bool exporting = false;

  double get maxSeconds => duration.inMilliseconds > 0 ? duration.inMilliseconds / 1000 : 1;
  String time(double seconds) {
    final d = Duration(milliseconds: (seconds * 1000).round());
    final mm = d.inMinutes.remainder(60).toString().padLeft(2,'0');
    final ss = d.inSeconds.remainder(60).toString().padLeft(2,'0');
    final tenth = (d.inMilliseconds.remainder(1000) ~/ 100).toString();
    return mm + ':' + ss + '.' + tenth;
  }

  Future<void> pickVideo() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.video);
      final path = result?.files.single.path;
      if (path == null) return;
      final next = VideoPlayerController.file(File(path));
      await next.initialize();
      await next.setLooping(true);
      final old = video;
      setState(() {
        video = next; videoPath = path; duration = next.value.duration;
        start = 0; end = duration.inMilliseconds / 1000; exportPath = null;
      });
      await old?.dispose();
      await next.play();
    } catch (e) { message('Unable to open video: ${e}'); }
  }

  Future<void> pickMusic() async {
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.audio);
      final file = result?.files.single;
      if (file?.path == null) return;
      setState(() { musicPath = file!.path; musicName = file.name; exportPath = null; });
    } catch (e) { message('Unable to add music: ${e}'); }
  }

  Future<void> exportVideo() async {
    if (videoPath == null || musicPath == null) {
      message('Choose a video and a music track first.'); return;
    }
    if (end - start <= .1) { message('Choose a valid trim range.'); return; }
    setState(() { exporting = true; exportPath = null; });
    try {
      await video?.pause();
      final dir = await getApplicationDocumentsDirectory();
      final out = '${dir.path}/zelvo_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final args = <String>[
        '-y','-ss',start.toStringAsFixed(3),'-i',videoPath!,
        '-i',musicPath!,'-t',(end-start).toStringAsFixed(3),
        '-map','0:v:0','-map','1:a:0','-c:v','mpeg4','-q:v','3',
        '-c:a','aac','-b:a','192k','-af','volume=${musicVolume.toStringAsFixed(2)}',
        '-movflags','+faststart',out,
      ];
      final session = await FFmpegKit.executeWithArguments(args);
      final code = await session.getReturnCode();
      if (ReturnCode.isSuccess(code) && await File(out).exists()) {
        setState(() => exportPath = out);
      } else {
        final logs = (await session.getAllLogsAsString()) ?? 'Unknown FFmpeg error';
        throw Exception(logs.length > 600 ? logs.substring(logs.length - 600) : logs);
      }
    } catch (e) { message('Export failed: ${e}'); }
    finally { if (mounted) setState(() => exporting = false); }
  }

  Future<void> shareExport() async {
    if (exportPath == null) return;
    await SharePlus.instance.share(ShareParams(
      files: [XFile(exportPath!)], text: 'Created with Zelvo Video Editor',
    ));
  }

  void message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value), backgroundColor: const Color(0xFF8D2639)));
  }

  @override
  void dispose() { video?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final player = video;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF101116), elevation: 0,
        title: const Text('ZELVO', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2.4)),
        actions: [Center(child: Padding(
          padding: const EdgeInsets.only(right: 18),
          child: Text('VIDEO EDITOR', style: TextStyle(fontSize: 10, color: Colors.white.withOpacity(.5), letterSpacing: 1.2)),
        ))],
      ),
      body: SafeArea(child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          heading('PREVIEW', '01'),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: pickVideo,
            child: Container(
              height: 215, clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18)),
              child: player != null && player.value.isInitialized
                ? Stack(alignment: Alignment.center, children: [
                    Center(child: AspectRatio(aspectRatio: player.value.aspectRatio, child: VideoPlayer(player))),
                    Positioned(right: 12,bottom: 12,child: circleButton(
                      player.value.isPlaying ? Icons.pause : Icons.play_arrow,
                      () => setState(() { player.value.isPlaying ? player.pause() : player.play(); }),
                    )),
                  ])
                : const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_circle_outline, size: 42, color: accent),
                    SizedBox(height: 12),
                    Text('Select a video to get started', style: TextStyle(fontWeight: FontWeight.w600)),
                    SizedBox(height: 5),
                    Text('Tap here to browse your videos', style: TextStyle(fontSize: 11, color: Colors.white54)),
                  ]),
            ),
          ),
          const SizedBox(height: 22),
          heading('TRIM VIDEO', '02'),
          const SizedBox(height: 12),
          card(child: videoPath == null ? const Text('Choose a video to enable trimming.', style: TextStyle(color: Colors.white54)) :
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                timeLabel('START',time(start)), timeLabel('END',time(end)),
              ]),
              RangeSlider(
                values: RangeValues(start,end), min: 0, max: maxSeconds,
                divisions: (maxSeconds * 10).round().clamp(1,10000),
                onChanged: (v) => setState(() { start=v.start; end=v.end; exportPath=null; }),
                onChangeEnd: (v) async {
                  await player?.seekTo(Duration(milliseconds: (v.start*1000).round()));
                  await player?.play();
                },
              ),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Drag handles to trim',style: TextStyle(color: Colors.white54,fontSize: 11)),
                Text('Duration: ${time(end-start)}',style: const TextStyle(color: accent,fontSize: 11,fontWeight: FontWeight.bold)),
              ]),
            ]),
          ),
          const SizedBox(height: 22),
          heading('BACKGROUND MUSIC', '03'),
          const SizedBox(height: 12),
          card(child: Column(children: [
            Row(children: [
              Container(width: 42,height: 42,decoration: BoxDecoration(color: accent.withOpacity(.14),borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.music_note,color: accent)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
                Text(musicName ?? 'No music selected',maxLines: 1,overflow: TextOverflow.ellipsis,style: const TextStyle(fontSize: 13,fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(musicPath == null ? 'Add an audio track' : 'Ready to use in your export',style: const TextStyle(fontSize: 11,color: Colors.white54)),
              ])),
              TextButton(onPressed: pickMusic,child: const Text('ADD MUSIC',style: TextStyle(color: accent,fontSize: 10,fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,children: [
              const Text('Music volume',style: TextStyle(fontSize: 12)),
              Text('${(musicVolume*100).round()}%',style: const TextStyle(color: accent,fontWeight: FontWeight.bold)),
            ]),
            Slider(value: musicVolume,min: 0,max: 1,onChanged: (v) => setState(() { musicVolume=v; exportPath=null; })),
          ])),
          const SizedBox(height: 24),
          SizedBox(height: 54,child: ElevatedButton.icon(
            onPressed: exporting ? null : exportVideo,
            icon: exporting ? const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white)) : const Icon(Icons.movie_creation_outlined),
            label: Text(exporting ? 'EXPORTING VIDEO...' : 'EXPORT VIDEO',style: const TextStyle(fontWeight: FontWeight.w800,letterSpacing: 1)),
            style: ElevatedButton.styleFrom(backgroundColor:accent,foregroundColor:Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
          )),
          if (exportPath != null) ...[
            const SizedBox(height: 12),
            Container(padding: const EdgeInsets.all(14),decoration: BoxDecoration(color: const Color(0xFF18372D),borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Icon(Icons.check_circle,color:Color(0xFF65D6A6)),
                const SizedBox(width:10),
                const Expanded(child: Text('Export complete. Share or save your video.',style:TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
                IconButton(onPressed:shareExport,icon:const Icon(Icons.share)),
              ]),
            ),
          ],
          const SizedBox(height: 18),
          Center(child: Text('ZELVO VIDEO EDITOR  •  SIMPLE EDITING',style:TextStyle(color:Colors.white.withOpacity(.25),fontSize:9,letterSpacing:1.1))),
        ],
      )),
    );
  }

  Widget heading(String text,String number) => Row(children: [
    Text(number,style:const TextStyle(color:accent,fontSize:11,fontWeight:FontWeight.w800)),
    const SizedBox(width:9),
    Text(text,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800,letterSpacing:1.1)),
    const SizedBox(width:10),
    Expanded(child:Container(height:1,color:Colors.white12)),
  ]);
  Widget card({required Widget child}) => Container(
    padding:const EdgeInsets.all(15),
    decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16),border:Border.all(color:Colors.white.withOpacity(.06))),
    child:child,
  );
  Widget timeLabel(String title,String value) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(title,style:const TextStyle(color:Colors.white54,fontSize:9,letterSpacing:1)),
    const SizedBox(height:4),
    Text(value,style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
  ]);
  Widget circleButton(IconData icon,VoidCallback tap) => Material(
    color:Colors.black.withOpacity(.65),shape:const CircleBorder(),
    child:InkWell(customBorder:const CircleBorder(),onTap:tap,child:Padding(padding:const EdgeInsets.all(11),child:Icon(icon,color:Colors.white))),
  );
}
