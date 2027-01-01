import '../models.dart';
import 'kinogo_provider.dart';
import 'rezka_provider.dart';

abstract class SiteProvider {
  const SiteProvider();

  static const kinogo = KinogoProvider();
  static const rezka = RezkaProvider();
  static const all = <SiteProvider>[kinogo, rezka];

  static SiteProvider named(String? id) => all.where((p) => p.id == id).firstOrNull ?? kinogo;

  // Saved library entries retain their original absolute URLs across switches.
  static SiteProvider forUrl(String url) {
    final uri = Uri.parse(url);
    return all.firstWhere((p) => uri.origin == p.base);
  }

  String get id;
  String get base;
  List<SiteCategory> get rows;
  List<(String, List<SiteCategory>)> get groups;
  bool get supportsSort => false;
  String cacheKey(String key) => '${key}_$id';
  String category(String path, int page) => '$base$path${page > 1 ? 'page/$page/' : ''}';
  String search(String query, int page);
  List<String> suggestions(int year, Iterable<String> genres);
  PageData parse(String source, String url);
}
