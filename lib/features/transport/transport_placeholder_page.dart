import 'package:flutter/material.dart';

class TransportPlaceholderPage extends StatelessWidget {
  const TransportPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Transport / Map: để MVP phase sau và sẽ merge sau.\n'
          'Khi merge sẽ dùng schema trips / trip_stops / trip_locations / trip_outbounds + Supabase Auth chung.',
          style: TextStyle(color: Colors.black54),
        ),
      ),
    );
  }
}
