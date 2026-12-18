// On the web the browser's HTTP cache keeps downloaded photos.

import 'package:material_ui/material_ui.dart';

ImageProvider<Object> cachedNetworkImage(String url) => NetworkImage(url);
