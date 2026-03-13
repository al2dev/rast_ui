import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

// --- Models ---

class WiFiStatus {
  final String status;
  final String? ip;
  final int? signal;

  WiFiStatus({required this.status, this.ip, this.signal});

  factory WiFiStatus.fromJson(Map<String, dynamic> json) {
    return WiFiStatus(
      status: json['status'] ?? 'disconnected',
      ip: json['ip'],
      signal: json['signal'],
    );
  }

  bool get isConnected => status == 'connected';
}

class WiFiNetwork {
  final String ssid;
  final int signal;

  WiFiNetwork({required this.ssid, required this.signal});

  factory WiFiNetwork.fromJson(Map<String, dynamic> json) {
    return WiFiNetwork(
      ssid: json['ssid'] ?? 'Unknown',
      signal: json['signal'] ?? 0,
    );
  }
}

// --- API Service ---

class ApiService {
  final String baseUrl = 'http://127.0.0.1:8000';

  Future<WiFiStatus> getStatus() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/wifi/status'));
      if (response.statusCode == 200) {
        return WiFiStatus.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      debugPrint('Error getting status: $e');
    }
    return WiFiStatus(status: 'disconnected');
  }

  Future<List<WiFiNetwork>> scanNetworks() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/wifi/scan'));
      if (response.statusCode == 200) {
        List<dynamic> data = jsonDecode(response.body);
        return data.map((item) => WiFiNetwork.fromJson(item)).toList();
      }
    } catch (e) {
      debugPrint('Error scanning: $e');
    }
    return [];
  }

  Future<bool> connect(String ssid, String password) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/wifi/connect'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'ssid': ssid, 'password': password}),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] ?? false;
      }
    } catch (e) {
      debugPrint('Error connecting: $e');
    }
    return false;
  }

  Future<bool> disconnect() async {
    try {
      final response = await http.post(Uri.parse('$baseUrl/wifi/disconnect'));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] ?? false;
      }
    } catch (e) {
      debugPrint('Error disconnecting: $e');
    }
    return false;
  }
}

// --- State Management ---

class AppState extends ChangeNotifier {
  final ApiService _api = ApiService();
  WiFiStatus? _currentStatus;
  List<WiFiNetwork> _networks = [];
  bool _isLoading = false;

  WiFiStatus? get currentStatus => _currentStatus;
  List<WiFiNetwork> get networks => _networks;
  bool get isLoading => _isLoading;

  Future<void> checkStatus() async {
    _currentStatus = await _api.getStatus();
    notifyListeners();
  }

  Future<void> scan() async {
    _isLoading = true;
    notifyListeners();
    _networks = await _api.scanNetworks();
    _isLoading = false;
    notifyListeners();
  }

  Future<bool> connect(String ssid, String password) async {
    _isLoading = true;
    notifyListeners();
    final success = await _api.connect(ssid, password);
    if (success) {
      await checkStatus();
    }
    _isLoading = false;
    notifyListeners();
    return success;
  }

  Future<void> disconnect() async {
    await _api.disconnect();
    await checkStatus();
  }
}

// --- Main App ---

void main() {
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState(),
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pi WiFi Terminal',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

// --- Screens ---

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final state = Provider.of<AppState>(context, listen: false);
    await state.checkStatus();
    if (!mounted) return;

    if (state.currentStatus?.isConnected ?? false) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const StatusScreen()),
      );
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const ScanScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.developer_board, size: 80, color: Colors.blueAccent),
            SizedBox(height: 20),
            Text('WiFi Terminal', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppState>().scan();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Available Networks'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, size: 30),
            onPressed: () => state.scan(),
          ),
        ],
      ),
      body: state.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              itemCount: state.networks.length,
              itemExtent: 60, // Fixed height for large touch target
              itemBuilder: (context, index) {
                final network = state.networks[index];
                return ListTile(
                  leading: const Icon(Icons.wifi, size: 30),
                  title: Text(network.ssid, style: const TextStyle(fontSize: 18)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('${network.signal}%'),
                      const SizedBox(width: 8),
                      Icon(_getSignalIcon(network.signal)),
                    ],
                  ),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PasswordScreen(ssid: network.ssid),
                      ),
                    );
                  },
                );
              },
            ),
    );
  }

  IconData _getSignalIcon(int signal) {
    if (signal > 75) return Icons.signal_wifi_4_bar;
    if (signal > 50) return Icons.network_wifi_3_bar;
    if (signal > 25) return Icons.network_wifi_2_bar;
    return Icons.network_wifi_1_bar;
  }
}

class PasswordScreen extends StatefulWidget {
  final String ssid;
  const PasswordScreen({super.key, required this.ssid});

  @override
  State<PasswordScreen> createState() => _PasswordScreenState();
}

class _PasswordScreenState extends State<PasswordScreen> {
  final TextEditingController _controller = TextEditingController();

  void _onKeyTap(String key) {
    setState(() {
      _controller.text += key;
    });
  }

  void _onBackspace() {
    if (_controller.text.isNotEmpty) {
      setState(() {
        _controller.text = _controller.text.substring(0, _controller.text.length - 1);
      });
    }
  }

  Future<void> _connect() async {
    final state = context.read<AppState>();
    final success = await state.connect(widget.ssid, _controller.text);
    if (!mounted) return;

    if (success) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const StatusScreen()),
        (route) => false,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to connect to WiFi')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Connect to ${widget.ssid}')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _controller,
              obscureText: true,
              readOnly: true, // Disable system keyboard
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                labelText: 'Password',
              ),
              style: const TextStyle(fontSize: 18),
            ),
          ),
          Expanded(
            child: CustomKeyboard(
              onKeyTap: _onKeyTap,
              onBackspace: _onBackspace,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(minimumSize: const Size(0, 50)),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 50),
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    ),
                    onPressed: _connect,
                    child: const Text('Connect'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CustomKeyboard extends StatelessWidget {
  final Function(String) onKeyTap;
  final VoidCallback onBackspace;

  const CustomKeyboard({super.key, required this.onKeyTap, required this.onBackspace});

  @override
  Widget build(BuildContext context) {
    final List<String> keys = [
      '1', '2', '3', '4', '5', '6', '7', '8', '9', '0',
      'q', 'w', 'e', 'r', 't', 'y', 'u', 'i', 'o', 'p',
      'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', '@',
      'z', 'x', 'c', 'v', 'b', 'n', 'm', '.', '_', '!',
    ];

    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 10,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        childAspectRatio: 1.0,
      ),
      itemCount: keys.length + 1,
      itemBuilder: (context, index) {
        if (index == keys.length) {
          return InkWell(
            onTap: onBackspace,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.grey[800],
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Icon(Icons.backspace_outlined, size: 20),
            ),
          );
        }
        return InkWell(
          onTap: () => onKeyTap(keys[index]),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.grey[900],
              borderRadius: BorderRadius.circular(4),
            ),
            child: Center(
              child: Text(
                keys[index],
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        );
      },
    );
  }
}

class StatusScreen extends StatefulWidget {
  const StatusScreen({super.key});

  @override
  State<StatusScreen> createState() => _StatusScreenState();
}

class _StatusScreenState extends State<StatusScreen> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      context.read<AppState>().checkStatus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _disconnect() async {
    await context.read<AppState>().disconnect();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const ScanScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final status = context.watch<AppState>().currentStatus;

    return Scaffold(
      appBar: AppBar(title: const Text('Connection Status')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildInfoRow(Icons.info_outline, 'Status', status?.status ?? 'Unknown'),
            const SizedBox(height: 12),
            _buildInfoRow(Icons.lan, 'IP Address', status?.ip ?? 'N/A'),
            const SizedBox(height: 12),
            _buildInfoRow(
              Icons.signal_wifi_4_bar,
              'Signal Quality',
              status?.signal != null ? '${status!.signal}%' : 'N/A',
            ),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 60,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                ),
                onPressed: _disconnect,
                icon: const Icon(Icons.wifi_off),
                label: const Text('Disconnect', style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 30, color: Colors.blueAccent),
        const SizedBox(width: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 14, color: Colors.grey)),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
      ],
    );
  }
}
