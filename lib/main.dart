import 'package:material_ui/material_ui.dart';

import 'data/database_helper.dart';
import 'screens/groups_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const HarcamaBolusturmeApp());
}

class HarcamaBolusturmeApp extends StatelessWidget {
  const HarcamaBolusturmeApp({super.key, this.databaseHelper});

  final DatabaseHelper? databaseHelper;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Harcama Bölüştürme',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: GroupsScreen(databaseHelper: databaseHelper),
    );
  }
}
