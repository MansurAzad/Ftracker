import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app.dart';
import 'data/providers/tracker_provider.dart';
void main(){ runApp(ChangeNotifierProvider(create:_=> TrackerProvider(), child: const FirozaApp())); }
