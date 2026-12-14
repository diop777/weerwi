import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../cosmic.dart';
import '../i18n.dart';

/// Polygone léger partagé pour le découpage territorial de la carte zoomée d'un pays.
class CountryOutlinePoly {
  final String isoA2;
  final String name;
  final List<List<Offset>> rings; // Offset(lon, lat)
  const CountryOutlinePoly({
    required this.isoA2,
    required this.name,
    required this.rings,
  });
}

// ═══════════════════════════════════════════════════════════════════════════════
// 1. CARTE INTERACTIVE ZOOMÉE : PAYS → RÉGIONS → QUARTIERS & VILLAGES (195 PAYS)
// ═══════════════════════════════════════════════════════════════════════════════

class ObservatoryCountryRegionZoomCard extends StatefulWidget {
  final String lang;
  final String criterion;
  final String countryCode;
  final String countryName;
  final String flag;
  final String activeLocalityName;
  final double activeLat;
  final double activeLon;
  final List<CountryOutlinePoly> worldPolys;
  final Map<String, dynamic>? countryZoomData;
  final Map<String, dynamic>? regionZoomData;
  final bool loadingCountry;
  final bool loadingRegion;
  final String zoomLevel; // 'country' | 'region'
  final String? selectedRegionName;
  final VoidCallback onBackToWorld;
  final VoidCallback onBackToCountry;
  final void Function(Map<String, dynamic> regionMap) onSelectRegion;
  final void Function(Map<String, dynamic> localityMap) onSelectLocality;

  const ObservatoryCountryRegionZoomCard({
    super.key,
    required this.lang,
    required this.criterion,
    required this.countryCode,
    required this.countryName,
    required this.flag,
    required this.activeLocalityName,
    required this.activeLat,
    required this.activeLon,
    required this.worldPolys,
    required this.countryZoomData,
    required this.regionZoomData,
    required this.loadingCountry,
    required this.loadingRegion,
    required this.zoomLevel,
    required this.selectedRegionName,
    required this.onBackToWorld,
    required this.onBackToCountry,
    required this.onSelectRegion,
    required this.onSelectLocality,
  });

  @override
  State<ObservatoryCountryRegionZoomCard> createState() => _ObservatoryCountryRegionZoomCardState();
}

class _ObservatoryCountryRegionZoomCardState extends State<ObservatoryCountryRegionZoomCard> {
  double _mapZoom = 1.0;
  double _baseZoom = 1.0;
  Offset _panOffset = Offset.zero;
  Offset? _lastFocal;
  String _searchFilter = '';

  String _tr(String fr, String en) => translateUi(widget.lang, fr, en);

  @override
  void didUpdateWidget(covariant ObservatoryCountryRegionZoomCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.countryCode != widget.countryCode ||
        oldWidget.zoomLevel != widget.zoomLevel ||
        oldWidget.selectedRegionName != widget.selectedRegionName) {
      _mapZoom = 1.0;
      _panOffset = Offset.zero;
      _searchFilter = '';
    }
  }

  static Color zoneColor(String z) {
    switch (z) {
      case 'A':
        return const Color(0xFF10B981); // Visible à l'œil nu (vert émeraude)
      case 'B':
        return const Color(0xFFFACC15); // Aide optique / possible œil nu (ambre/or)
      case 'C':
        return const Color(0xFF38BDF8); // Difficilement visible / instruments seuls (bleu cyan)
      default:
        return const Color(0xFFEF4444); // Non visible (rouge corail)
    }
  }

  String _zoneLabel(String z) {
    switch (z) {
      case 'A':
        return _tr('Œil nu', 'Naked eye');
      case 'B':
        return _tr('Aide optique / Possible', 'Optical / Possible');
      case 'C':
        return _tr('Télescope seul', 'Telescope only');
      default:
        return _tr('Non visible', 'Not visible');
    }
  }

  ({double minLat, double maxLat, double minLon, double maxLon}) _computeViewportBounds(
    List<Map<String, dynamic>> items,
    bool isRegionLevel,
  ) {
    double minLat = 90, maxLat = -90, minLon = 180, maxLon = -180;
    bool hasPoly = false;

    if (!isRegionLevel) {
      for (final p in widget.worldPolys) {
        if (p.isoA2 == widget.countryCode) {
          for (final ring in p.rings) {
            for (final pt in ring) {
              // Évite d'étirer la métropole avec les territoires ultra-marins très éloignés (> 28° d'écart)
              if (items.isNotEmpty) {
                final refLat = (items.first['lat'] as num).toDouble();
                final refLon = (items.first['lon'] as num).toDouble();
                if ((pt.dy - refLat).abs() > 26 || (pt.dx - refLon).abs() > 34) continue;
              }
              hasPoly = true;
              if (pt.dy < minLat) minLat = pt.dy;
              if (pt.dy > maxLat) maxLat = pt.dy;
              if (pt.dx < minLon) minLon = pt.dx;
              if (pt.dx > maxLon) maxLon = pt.dx;
            }
          }
        }
      }
    }

    for (final it in items) {
      final la = (it['lat'] as num?)?.toDouble();
      final lo = (it['lon'] as num?)?.toDouble();
      if (la == null || lo == null) continue;
      if (hasPoly && !isRegionLevel && items.isNotEmpty) {
        final refLat = (items.first['lat'] as num).toDouble();
        final refLon = (items.first['lon'] as num).toDouble();
        if ((la - refLat).abs() > 28 || (lo - refLon).abs() > 36) continue;
      }
      if (la < minLat) minLat = la;
      if (la > maxLat) maxLat = la;
      if (lo < minLon) minLon = lo;
      if (lo > maxLon) maxLon = lo;
    }

    if (minLat > maxLat) {
      minLat = widget.activeLat - 1.0;
      maxLat = widget.activeLat + 1.0;
      minLon = widget.activeLon - 1.0;
      maxLon = widget.activeLon + 1.0;
    }

    final spanLat = math.max(isRegionLevel ? 0.10 : 0.65, maxLat - minLat);
    final spanLon = math.max(isRegionLevel ? 0.10 : 0.65, maxLon - minLon);
    final padLat = spanLat * (isRegionLevel ? 0.24 : 0.16);
    final padLon = spanLon * (isRegionLevel ? 0.24 : 0.16);
    return (
      minLat: minLat - padLat,
      maxLat: maxLat + padLat,
      minLon: minLon - padLon,
      maxLon: maxLon + padLon,
    );
  }

  void _handleMapTap(
    Offset localPos,
    Size mapSize,
    List<Map<String, dynamic>> items,
    ({double minLat, double maxLat, double minLon, double maxLon}) bounds,
    bool isRegionLevel,
  ) {
    if (items.isEmpty) return;
    Map<String, dynamic>? closest;
    double bestDist = 44.0; // rayon tactile généreux sur smartphone
    for (final it in items) {
      final la = (it['lat'] as num?)?.toDouble() ?? 0.0;
      final lo = (it['lon'] as num?)?.toDouble() ?? 0.0;
      final pt = _ZoomedCountryMapPainter.projectLatLon(
        lat: la,
        lon: lo,
        size: mapSize,
        bounds: bounds,
        zoom: _mapZoom,
        pan: _panOffset,
      );
      final d = (pt - localPos).distance;
      if (d < bestDist) {
        bestDist = d;
        closest = it;
      }
    }
    // En vue Pays, si l'utilisateur touche à l'intérieur d'une zone régionale (Voronoï), sélectionne la région la plus proche
    if (closest == null && !isRegionLevel) {
      double minGeoD = double.infinity;
      for (final it in items) {
        final la = (it['lat'] as num?)?.toDouble() ?? 0.0;
        final lo = (it['lon'] as num?)?.toDouble() ?? 0.0;
        final pt = _ZoomedCountryMapPainter.projectLatLon(
          lat: la,
          lon: lo,
          size: mapSize,
          bounds: bounds,
          zoom: _mapZoom,
          pan: _panOffset,
        );
        final d = (pt - localPos).distance;
        if (d < minGeoD && d < mapSize.shortestSide * 0.42) {
          minGeoD = d;
          closest = it;
        }
      }
    }

    if (closest != null) {
      if (isRegionLevel) {
        widget.onSelectLocality(closest);
      } else {
        widget.onSelectRegion(closest);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRegion = widget.zoomLevel == 'region';
    final regions = ((widget.countryZoomData?['regions'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final localities = ((widget.regionZoomData?['localities'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final items = isRegion ? localities : regions;
    final activeZoomMap = isRegion ? widget.regionZoomData : widget.countryZoomData;
    final zCounts = (activeZoomMap?['zone_counts'] as Map<String, dynamic>?) ?? const {};
    final loading = isRegion ? widget.loadingRegion : widget.loadingCountry;
    final subKind = (widget.regionZoomData?['subdivision_kind'] as String?) ?? 'communes_and_villages';
    final bounds = _computeViewportBounds(items, isRegion);

    final filteredItems = _searchFilter.isEmpty
        ? items
        : items.where((it) {
            final label = ((isRegion ? it['name'] : it['region']) as String? ?? '').toLowerCase();
            final sub = ((isRegion ? it['department'] : it['capital']) as String? ?? '').toLowerCase();
            return label.contains(_searchFilter.toLowerCase()) || sub.contains(_searchFilter.toLowerCase());
          }).toList();

    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0B1333), Color(0xFF060A1E)],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.38), width: 1.2),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.55), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Fil d'Ariane interactif : Monde (195 pays) > Pays (Régions) > Région (Quartiers & Villages)
          Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.28),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
              border: Border(bottom: BorderSide(color: Colors.white.withOpacity(0.08))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: isRegion ? widget.onBackToCountry : widget.onBackToWorld,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: kCyan.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: kCyan.withOpacity(0.45)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.arrow_back_rounded, color: kCyan, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              isRegion ? _tr('Carte Pays', 'Country Map') : _tr('Carte Mondiale', 'World Map'),
                              style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w900),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _breadcrumbPill(
                              label: '🌍 ${_tr('Monde', 'World')}',
                              active: false,
                              onTap: widget.onBackToWorld,
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 4),
                              child: Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 15),
                            ),
                            _breadcrumbPill(
                              label: '${widget.flag} ${widget.countryName}',
                              active: !isRegion,
                              onTap: isRegion ? widget.onBackToCountry : () {},
                            ),
                            if (isRegion && widget.selectedRegionName != null) ...[
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 4),
                                child: Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 15),
                              ),
                              _breadcrumbPill(
                                label: '📍 ${widget.selectedRegionName}',
                                active: true,
                                onTap: () {},
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (loading)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 1.8, color: kGold),
                      ),
                  ],
                ),
                const SizedBox(height: 7),
                Text(
                  isRegion
                      ? (subKind == 'quartiers_and_communes'
                          ? _tr(
                              'ZOOM RÉGION • Quartiers, communes & localités de ${widget.selectedRegionName} (touchez un quartier pour voir son ciel exact)',
                              'REGION ZOOM • Districts, municipalities & localities in ${widget.selectedRegionName} (tap to inspect exact sky)',
                            )
                          : _tr(
                              'ZOOM RÉGION • Communes, départements & villages de ${widget.selectedRegionName} (touchez un village pour voir son ciel exact)',
                              'REGION ZOOM • Towns & villages in ${widget.selectedRegionName} (tap any village to inspect its exact sky)',
                            ))
                      : _tr(
                          'ZOOM PAYS • Visibilité de la Lune par région en ${widget.countryName} (cliquez sur une région pour voir ses quartiers & villages)',
                          'COUNTRY ZOOM • Lunar visibility across regions of ${widget.countryName} (tap a region to explore its districts & villages)',
                        ),
                  style: const TextStyle(color: Colors.white70, fontSize: 10.5, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),

          // 2. Canevas Cartographique Vectoriel Interactif (Frontières Pays + Régions colorées + Lune sur chaque zone)
          SizedBox(
            height: 288,
            child: LayoutBuilder(
              builder: (ctx, constraints) {
                final mapSize = Size(constraints.maxWidth, 288);
                return Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        onScaleStart: (d) {
                          _lastFocal = d.localFocalPoint;
                          _baseZoom = _mapZoom;
                        },
                        onScaleUpdate: (d) {
                          setState(() {
                            if (d.pointerCount >= 2) {
                              _mapZoom = (_baseZoom * d.scale).clamp(0.85, 4.5);
                            } else if (_lastFocal != null) {
                              _panOffset += d.localFocalPoint - _lastFocal!;
                            }
                            _lastFocal = d.localFocalPoint;
                          });
                        },
                        onTapUp: (d) => _handleMapTap(d.localPosition, mapSize, items, bounds, isRegion),
                        child: ClipRect(
                          child: CustomPaint(
                            size: mapSize,
                            painter: _ZoomedCountryMapPainter(
                              countryCode: widget.countryCode,
                              worldPolys: widget.worldPolys,
                              items: items,
                              isRegionLevel: isRegion,
                              bounds: bounds,
                              zoom: _mapZoom,
                              pan: _panOffset,
                              activeLocalityName: widget.activeLocalityName,
                              selectedRegionName: widget.selectedRegionName,
                            ),
                          ),
                        ),
                      ),
                    ),

                    // Badge supérieur gauche indiquant le nombre de régions / localités analysées
                    Positioned(
                      left: 10,
                      top: 10,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF05091B).withOpacity(0.84),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: kGold.withOpacity(0.45)),
                          ),
                          child: Text(
                            isRegion
                                ? '🌙 ${items.length} ${_tr('quartiers & villages analysés', 'districts & villages analyzed')}'
                                : '🌙 ${items.length} ${_tr('régions cartographiées', 'mapped regions')}',
                            style: const TextStyle(color: kGold, fontSize: 10.5, fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    ),

                    // Contrôles Zoom + / Zoom - / Réinitialiser
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _miniMapBtn(Icons.add_rounded, () {
                            setState(() => _mapZoom = (_mapZoom * 1.28).clamp(0.85, 4.5));
                          }),
                          const SizedBox(height: 5),
                          _miniMapBtn(Icons.remove_rounded, () {
                            setState(() => _mapZoom = (_mapZoom / 1.28).clamp(0.85, 4.5));
                          }),
                          const SizedBox(height: 5),
                          _miniMapBtn(Icons.center_focus_strong_rounded, () {
                            setState(() {
                              _mapZoom = 1.0;
                              _panOffset = Offset.zero;
                            });
                          }),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),

          // 3. Bilan statistique coloré de visibilité dans le pays ou la région
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.32),
              border: Border.symmetric(horizontal: BorderSide(color: Colors.white.withOpacity(0.07))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _statBadge(zoneColor('A'), _tr('Œil nu', 'Naked eye'), zCounts['A'] ?? 0),
                _statBadge(zoneColor('B'), _tr('Optique/Possible', 'Possible'), zCounts['B'] ?? 0),
                _statBadge(zoneColor('C'), _tr('Difficile', 'Difficult'), zCounts['C'] ?? 0),
                _statBadge(zoneColor('D'), _tr('Non visible', 'Not visible'), zCounts['D'] ?? 0),
              ],
            ),
          ),

          // 4. Grille interactive des Régions (Niveau 2) ou des Quartiers & Villages (Niveau 3)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (items.length > 6) ...[
                  SizedBox(
                    height: 36,
                    child: TextField(
                      onChanged: (v) => setState(() => _searchFilter = v.trim()),
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                      decoration: InputDecoration(
                        hintText: isRegion
                            ? _tr('Filtrer un quartier, commune ou village…', 'Filter district, town, or village…')
                            : _tr('Filtrer une région ou province…', 'Filter a region or province…'),
                        hintStyle: const TextStyle(color: Colors.white38, fontSize: 11.5),
                        prefixIcon: const Icon(Icons.search_rounded, color: kCyan, size: 16),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.05),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(11), borderSide: BorderSide.none),
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                ],
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 215),
                  child: filteredItems.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Center(
                            child: Text(
                              loading
                                  ? _tr('Calcul astronomique NASA DE421 en cours…', 'Computing NASA DE421 visibility…')
                                  : _tr('Aucune localité correspondante', 'No matching locality'),
                              style: const TextStyle(color: Colors.white54, fontSize: 11.5),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: filteredItems.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (_, idx) {
                            final it = filteredItems[idx];
                            final z = (it['zone'] as String?) ?? 'D';
                            final zc = zoneColor(z);
                            final title = (isRegion ? it['name'] : it['region']) as String? ?? '';
                            final subtitle = isRegion
                                ? '${it['type'] ?? ''} • ${_tr('Coucher', 'Sunset')} ${it['sunset'] ?? '--:--'} → 🌙 ${it['moonset'] ?? '--:--'}'
                                : '${_tr('Chef-lieu', 'Center')}: ${it['capital'] ?? title} • 🌅 ${it['sunset'] ?? '--:--'} → 🌙 ${it['moonset'] ?? '--:--'}';
                            final isSelected = isRegion
                                ? title.toLowerCase() == widget.activeLocalityName.toLowerCase()
                                : title.toLowerCase() == (widget.selectedRegionName ?? '').toLowerCase();

                            return InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => isRegion ? widget.onSelectLocality(it) : widget.onSelectRegion(it),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                decoration: BoxDecoration(
                                  color: isSelected ? zc.withOpacity(0.18) : Colors.white.withOpacity(0.045),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected ? zc : zc.withOpacity(0.32),
                                    width: isSelected ? 1.4 : 0.9,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: zc.withOpacity(0.18),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Text(
                                        z == 'A' ? '🌙' : (z == 'B' ? '🌓' : (z == 'C' ? '🔭' : '🌑')),
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            title,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12.2,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            subtitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Colors.white60, fontSize: 10.3),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: zc.withOpacity(0.16),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            _zoneLabel(z),
                                            style: TextStyle(color: zc, fontSize: 9.8, fontWeight: FontWeight.w900),
                                          ),
                                          if (!isRegion) ...[
                                            const SizedBox(width: 3),
                                            Icon(Icons.zoom_in_rounded, color: zc, size: 13),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _breadcrumbPill({required String label, required bool active, required VoidCallback onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active ? kGold.withOpacity(0.20) : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? kGold : Colors.white12),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? kGold : Colors.white70,
            fontSize: 10.5,
            fontWeight: active ? FontWeight.w900 : FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _miniMapBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(9),
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: const Color(0xFF0A1230).withOpacity(0.88),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Colors.white24),
        ),
        child: Icon(icon, color: Colors.white, size: 16),
      ),
    );
  }

  Widget _statBadge(Color col, String label, dynamic count) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(
          '$label ($count)',
          style: const TextStyle(color: Colors.white, fontSize: 9.8, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _ZoomedCountryMapPainter extends CustomPainter {
  final String countryCode;
  final List<CountryOutlinePoly> worldPolys;
  final List<Map<String, dynamic>> items;
  final bool isRegionLevel;
  final ({double minLat, double maxLat, double minLon, double maxLon}) bounds;
  final double zoom;
  final Offset pan;
  final String activeLocalityName;
  final String? selectedRegionName;

  const _ZoomedCountryMapPainter({
    required this.countryCode,
    required this.worldPolys,
    required this.items,
    required this.isRegionLevel,
    required this.bounds,
    required this.zoom,
    required this.pan,
    required this.activeLocalityName,
    required this.selectedRegionName,
  });

  static Offset projectLatLon({
    required double lat,
    required double lon,
    required Size size,
    required ({double minLat, double maxLat, double minLon, double maxLon}) bounds,
    required double zoom,
    required Offset pan,
  }) {
    final midLatRad = ((bounds.minLat + bounds.maxLat) * 0.5) * math.pi / 180.0;
    final cosLat = math.max(0.28, math.cos(midLatRad));
    final dLon = (bounds.maxLon - bounds.minLon) * cosLat;
    final dLat = bounds.maxLat - bounds.minLat;

    final scaleBase = math.min((size.width - 28) / math.max(1e-4, dLon), (size.height - 28) / math.max(1e-4, dLat));
    final scale = scaleBase * zoom;

    final cLon = (bounds.minLon + bounds.maxLon) * 0.5;
    final cLat = (bounds.minLat + bounds.maxLat) * 0.5;

    final x = size.width * 0.5 + (lon - cLon) * cosLat * scale + pan.dx;
    final y = size.height * 0.5 - (lat - cLat) * scale + pan.dy;
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // Fond atlas spatial sombre élégant (inspiré de la carte sombre haute précision)
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0.0, -0.1),
          radius: 0.95,
          colors: [Color(0xFF151C38), Color(0xFF070A18)],
        ).createShader(rect),
    );

    // Quadrillage cartographique fin
    final gridPaint = Paint()
      ..color = const Color(0xFF38BDF8).withOpacity(0.08)
      ..strokeWidth = 0.8;
    for (int i = 1; i < 8; i++) {
      final gx = size.width * (i / 8.0);
      canvas.drawLine(Offset(gx, 0), Offset(gx, size.height), gridPaint);
    }
    for (int j = 1; j < 6; j++) {
      final gy = size.height * (j / 6.0);
      canvas.drawLine(Offset(0, gy), Offset(size.width, gy), gridPaint);
    }

    // Pays voisins en silhouette sombre discrète + découpe exacte du pays sélectionné
    final neighborFill = Paint()..color = const Color(0xFF1A2236).withOpacity(0.55);
    final neighborStroke = Paint()
      ..color = Colors.white.withOpacity(0.11)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    final countryPath = Path();
    bool hasCountryPoly = false;

    for (final p in worldPolys) {
      final isTarget = p.isoA2 == countryCode;
      for (final ring in p.rings) {
        final ringPath = Path();
        for (int i = 0; i < ring.length; i++) {
          final pt = projectLatLon(
            lat: ring[i].dy,
            lon: ring[i].dx,
            size: size,
            bounds: bounds,
            zoom: zoom,
            pan: pan,
          );
          if (i == 0) {
            ringPath.moveTo(pt.dx, pt.dy);
          } else {
            ringPath.lineTo(pt.dx, pt.dy);
          }
        }
        ringPath.close();
        if (isTarget) {
          countryPath.addPath(ringPath, Offset.zero);
          hasCountryPoly = true;
        } else {
          canvas.drawPath(ringPath, neighborFill);
          canvas.drawPath(ringPath, neighborStroke);
        }
      }
    }

    // Remplissage intérieur du pays + coloration régionale de visibilité lunaire (maillage Voronoï découpé par les frontières du pays)
    if (hasCountryPoly) {
      canvas.drawPath(countryPath, Paint()..color = const Color(0xFF1E2D4D));
      if (items.isNotEmpty) {
        canvas.save();
        canvas.clipPath(countryPath);
        const int cols = 34, rows = 24;
        final cw = size.width / cols, ch = size.height / rows;
        final projPts = items
            .map((it) => (
                  projectLatLon(
                    lat: (it['lat'] as num).toDouble(),
                    lon: (it['lon'] as num).toDouble(),
                    size: size,
                    bounds: bounds,
                    zoom: zoom,
                    pan: pan,
                  ),
                  ObservatoryCountryRegionZoomCardStateHelper.zoneColor((it['zone'] as String?) ?? 'D'),
                ))
            .toList();

        for (int r = 0; r < rows; r++) {
          for (int c = 0; c < cols; c++) {
            final cellCenter = Offset((c + 0.5) * cw, (r + 0.5) * ch);
            Color bestCol = const Color(0xFF64748B);
            double bestD2 = double.infinity;
            for (final pp in projPts) {
              final dx = pp.$1.dx - cellCenter.dx, dy = pp.$1.dy - cellCenter.dy;
              final d2 = dx * dx + dy * dy;
              if (d2 < bestD2) {
                bestD2 = d2;
                bestCol = pp.$2;
              }
            }
            canvas.drawRect(
              Rect.fromLTWH(c * cw - 0.5, r * ch - 0.5, cw + 1.0, ch + 1.0),
              Paint()..color = bestCol.withOpacity(isRegionLevel ? 0.16 : 0.30),
            );
          }
        }
        canvas.restore();
      }

      // Contour lumineux haute définition du pays sélectionné
      canvas.drawPath(
        countryPath,
        Paint()
          ..color = const Color(0xFF38BDF8).withOpacity(0.32)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.2,
      );
      canvas.drawPath(
        countryPath,
        Paint()
          ..color = const Color(0xFFE0F2FE).withOpacity(0.92)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    // En vue Région (Quartiers & Villages), ajoute un radar local concentrique et les liaisons vers le chef-lieu
    if (isRegionLevel && items.isNotEmpty) {
      final hub = projectLatLon(
        lat: (items.first['lat'] as num).toDouble(),
        lon: (items.first['lon'] as num).toDouble(),
        size: size,
        bounds: bounds,
        zoom: zoom,
        pan: pan,
      );
      for (final rad in [42.0, 88.0, 136.0]) {
        canvas.drawCircle(
          hub,
          rad * zoom,
          Paint()
            ..color = kCyan.withOpacity(0.11)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9,
        );
      }
      for (int i = 1; i < items.length; i++) {
        final p = projectLatLon(
          lat: (items[i]['lat'] as num).toDouble(),
          lon: (items[i]['lon'] as num).toDouble(),
          size: size,
          bounds: bounds,
          zoom: zoom,
          pan: pan,
        );
        canvas.drawLine(
          hub,
          p,
          Paint()
            ..color = Colors.white.withOpacity(0.10)
            ..strokeWidth = 0.85,
        );
      }
    }

    // Marqueurs Lune & Étiquettes des Régions ou des Quartiers/Villages (avec anti-collision d'étiquettes)
    final placedLabels = <Rect>[];
    for (int idx = 0; idx < items.length; idx++) {
      final it = items[idx];
      final la = (it['lat'] as num?)?.toDouble() ?? 0.0;
      final lo = (it['lon'] as num?)?.toDouble() ?? 0.0;
      final z = (it['zone'] as String?) ?? 'D';
      final col = ObservatoryCountryRegionZoomCardStateHelper.zoneColor(z);
      final label = ((isRegionLevel ? it['name'] : it['region']) as String?) ?? '';
      final pt = projectLatLon(lat: la, lon: lo, size: size, bounds: bounds, zoom: zoom, pan: pan);
      if (pt.dx < -30 || pt.dx > size.width + 30 || pt.dy < -20 || pt.dy > size.height + 20) continue;

      final isActive = isRegionLevel
          ? label.toLowerCase() == activeLocalityName.toLowerCase()
          : label.toLowerCase() == (selectedRegionName ?? '').toLowerCase();

      // Halo lumineux + pastille croissant lunaire sur chaque région/village
      canvas.drawCircle(
        pt,
        isActive ? 16.0 : 11.5,
        Paint()..color = col.withOpacity(isActive ? 0.36 : 0.22),
      );
      canvas.drawCircle(
        pt,
        isActive ? 7.5 : 5.8,
        Paint()..color = const Color(0xFF081029),
      );
      canvas.drawCircle(
        pt,
        isActive ? 7.5 : 5.8,
        Paint()
          ..color = isActive ? kGold : col
          ..style = PaintingStyle.stroke
          ..strokeWidth = isActive ? 2.0 : 1.5,
      );
      // Dessine un mini croissant lunaire à l'intérieur du marqueur si visible (zones A/B/C), ou un point sombre si D
      if (z != 'D') {
        canvas.drawCircle(pt, 3.3, Paint()..color = col);
        canvas.drawCircle(pt + const Offset(-1.4, -0.8), 2.8, Paint()..color = const Color(0xFF081029));
      } else {
        canvas.drawCircle(pt, 2.2, Paint()..color = col.withOpacity(0.75));
      }

      // Étiquette texte lisible sans chevauchement
      final tp = TextPainter(
        text: TextSpan(
          text: label.length > 17 ? '${label.substring(0, 16)}…' : label,
          style: TextStyle(
            color: isActive ? kGold : Colors.white,
            fontSize: isActive ? 10.5 : 9.5,
            fontWeight: isActive ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      final boxRect = Rect.fromCenter(
        center: Offset(pt.dx, pt.dy - (isActive ? 18 : 15)),
        width: tp.width + 10,
        height: tp.height + 4,
      );
      final collides = !isActive && placedLabels.any((r) => r.overlaps(boxRect));
      if (!collides) {
        placedLabels.add(boxRect);
        final rrect = RRect.fromRectAndRadius(boxRect, const Radius.circular(6));
        canvas.drawRRect(rrect, Paint()..color = const Color(0xFF05091A).withOpacity(0.84));
        canvas.drawRRect(
          rrect,
          Paint()
            ..color = (isActive ? kGold : col).withOpacity(0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.9,
        );
        tp.paint(canvas, Offset(boxRect.left + 5, boxRect.top + 2));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ZoomedCountryMapPainter old) {
    return old.countryCode != countryCode ||
        old.isRegionLevel != isRegionLevel ||
        old.zoom != zoom ||
        old.pan != pan ||
        old.items != items ||
        old.activeLocalityName != activeLocalityName ||
        old.selectedRegionName != selectedRegionName;
  }
}

class ObservatoryCountryRegionZoomCardStateHelper {
  static Color zoneColor(String z) => _ObservatoryCountryRegionZoomCardState.zoneColor(z);
}

// ═══════════════════════════════════════════════════════════════════════════════
// 2. SIMULATEUR DU CIEL LOCAL À L'HEURE EXACTE (DANS CHAQUE PAYS / QUARTIER / VILLAGE)
// ═══════════════════════════════════════════════════════════════════════════════

class ObservatoryLocalHorizonSkyCard extends StatelessWidget {
  final String lang;
  final String criterion;
  final String localityName;
  final String countryName;
  final String flag;
  final double utcOffset;
  final DateTime simUtc;
  final Map<String, dynamic> selectedLocation;
  final Map<String, dynamic> celestial3d;
  final void Function(double utcMinutes) onScrubUtcMinutes;

  const ObservatoryLocalHorizonSkyCard({
    super.key,
    required this.lang,
    required this.criterion,
    required this.localityName,
    required this.countryName,
    required this.flag,
    required this.utcOffset,
    required this.simUtc,
    required this.selectedLocation,
    required this.celestial3d,
    required this.onScrubUtcMinutes,
  });

  String _tr(String fr, String en) => translateUi(lang, fr, en);

  static int? _parseHmToLocalMinutes(String? hm) {
    if (hm == null || !hm.contains(':')) return null;
    final clean = hm.trim().split(' ').first;
    final parts = clean.split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return (h * 60 + m).clamp(0, 1439);
  }

  double _localMinToUtcMin(int localMin) {
    double u = localMin - utcOffset * 60.0;
    while (u < 0) {
      u += 1440.0;
    }
    while (u >= 1440.0) {
      u -= 1440.0;
    }
    return u;
  }

  /// Interpole en temps réel (60 FPS) la hauteur, l'azimut et l'inclinaison du croissant
  /// à la minute exacte choisie par l'utilisateur depuis la piste 24h NASA JPL DE421.
  ({
    String localHm,
    double sunAlt,
    double sunAz,
    double moonAlt,
    double moonAz,
    double limbTiltDeg,
    bool moonPresent,
    String statusCode,
    String statusText,
  }) _evaluateSkyAtCurrentInstant() {
    final uMin = simUtc.hour * 60.0 + simUtc.minute + simUtc.second / 60.0;
    final locTotalMin = ((uMin + utcOffset * 60.0) % 1440.0 + 1440.0) % 1440.0;
    final lh = (locTotalMin ~/ 60).toString().padLeft(2, '0');
    final lm = (locTotalMin.floor() % 60).toString().padLeft(2, '0');
    final localHm = '$lh:$lm';

    final track = ((selectedLocation['sky_day_track'] as List?) ?? const []).cast<Map<String, dynamic>>();
    final liveFallback = (selectedLocation['live_sky_at_utc'] as Map<String, dynamic>?) ?? const {};

    double sAlt = (liveFallback['sun_alt_deg'] as num?)?.toDouble() ?? -3.5;
    double sAz = (liveFallback['sun_az_deg'] as num?)?.toDouble() ?? 266.0;
    double mAlt = (liveFallback['moon_alt_deg'] as num?)?.toDouble() ?? 7.0;
    double mAz = (liveFallback['moon_az_deg'] as num?)?.toDouble() ?? 262.0;
    double tilt = (liveFallback['bright_limb_tilt_deg'] as num?)?.toDouble() ?? -85.0;

    if (track.length >= 2) {
      Map<String, dynamic> p0 = track.first;
      Map<String, dynamic> p1 = track.last;
      for (int i = 0; i < track.length - 1; i++) {
        final u0 = (track[i]['u'] as num).toDouble();
        final u1 = (track[i + 1]['u'] as num).toDouble();
        if (uMin >= u0 && uMin <= u1) {
          p0 = track[i];
          p1 = track[i + 1];
          break;
        }
      }
      final u0 = (p0['u'] as num).toDouble();
      final u1 = (p1['u'] as num).toDouble();
      final t = (u1 - u0).abs() < 1e-6 ? 0.0 : ((uMin - u0) / (u1 - u0)).clamp(0.0, 1.0);

      double lerpAng(double a, double b, double f) {
        final d = ((b - a + 540.0) % 360.0) - 180.0;
        return (a + d * f + 360.0) % 360.0;
      }

      sAlt = (p0['sa'] as num).toDouble() * (1 - t) + (p1['sa'] as num).toDouble() * t;
      mAlt = (p0['ma'] as num).toDouble() * (1 - t) + (p1['ma'] as num).toDouble() * t;
      sAz = lerpAng((p0['saz'] as num).toDouble(), (p1['saz'] as num).toDouble(), t);
      mAz = lerpAng((p0['maz'] as num).toDouble(), (p1['maz'] as num).toDouble(), t);
      tilt = lerpAng((p0['tilt'] as num).toDouble(), (p1['tilt'] as num).toDouble(), t);
      if (tilt > 180) tilt -= 360;
    }

    final odehCode = (selectedLocation['odeh_code'] as String?) ?? 'D';
    final yallopCode = (selectedLocation['yallop_code'] as String?) ?? 'F';
    final zone = criterion == 'odeh'
        ? odehCode
        : ((yallopCode == 'E' || yallopCode == 'F') ? 'D' : (yallopCode == 'D' ? 'C' : yallopCode));
    final ageH = (selectedLocation['age_hours'] as num?)?.toDouble() ??
        (celestial3d['lunar_age_hours'] as num?)?.toDouble() ??
        20.0;

    String statusCode;
    String statusText;
    if (mAlt <= 0.0) {
      statusCode = 'absent';
      statusText = _tr(
        'À $localHm à $localityName : la Lune est ABSENTE du ciel (sous l’horizon : ${mAlt.toStringAsFixed(1)}°).',
        'At $localHm in $localityName: the Moon is ABSENT from the sky (below horizon: ${mAlt.toStringAsFixed(1)}°).',
      );
    } else if (sAlt > 0.25) {
      statusCode = 'daylight';
      statusText = _tr(
        'À $localHm à $localityName : la Lune est PRÉSENTE dans le ciel (Alt +${mAlt.toStringAsFixed(1)}°), masquée par la lumière du jour.',
        'At $localHm in $localityName: Moon is PRESENT in the sky (Alt +${mAlt.toStringAsFixed(1)}°), masked by daylight.',
      );
    } else if (ageH <= 0.0) {
      statusCode = 'faint';
      statusText = _tr(
        'À $localHm : avant la conjonction astronomique, aucun nouveau croissant visible.',
        'At $localHm: prior to conjunction, no new crescent visible.',
      );
    } else if (zone == 'A') {
      statusCode = 'naked_eye';
      statusText = _tr(
        'À $localHm à $localityName : Lune PRÉSENTE au-dessus de l’horizon (Alt +${mAlt.toStringAsFixed(1)}°, Az ${mAz.toStringAsFixed(0)}°) • Visible à l’œil nu.',
        'At $localHm in $localityName: Moon PRESENT above horizon (Alt +${mAlt.toStringAsFixed(1)}°, Az ${mAz.toStringAsFixed(0)}°) • Visible to naked eye.',
      );
    } else if (zone == 'B') {
      statusCode = 'optical_possible';
      statusText = _tr(
        'À $localHm à $localityName : Lune PRÉSENTE (Alt +${mAlt.toStringAsFixed(1)}°, Az ${mAz.toStringAsFixed(0)}°) • Aide optique conseillée / œil nu possible.',
        'At $localHm in $localityName: Moon PRESENT (Alt +${mAlt.toStringAsFixed(1)}°, Az ${mAz.toStringAsFixed(0)}°) • Binoculars advised / naked eye possible.',
      );
    } else if (zone == 'C') {
      statusCode = 'telescope';
      statusText = _tr(
        'À $localHm à $localityName : Lune PRÉSENTE bas sur l’horizon (Alt +${mAlt.toStringAsFixed(1)}°) • Aide optique requise.',
        'At $localHm in $localityName: Moon PRESENT low on horizon (Alt +${mAlt.toStringAsFixed(1)}°) • Optical aid required.',
      );
    } else {
      statusCode = 'faint';
      statusText = _tr(
        'À $localHm à $localityName : la Lune est encore au-dessus de l’horizon (+${mAlt.toStringAsFixed(1)}°), mais croissant trop fin pour être aperçu.',
        'At $localHm in $localityName: Moon is above horizon (+${mAlt.toStringAsFixed(1)}°), but crescent is too thin to be seen.',
      );
    }

    return (
      localHm: localHm,
      sunAlt: sAlt,
      sunAz: sAz,
      moonAlt: mAlt,
      moonAz: mAz,
      limbTiltDeg: tilt,
      moonPresent: mAlt > 0.0,
      statusCode: statusCode,
      statusText: statusText,
    );
  }

  Color _statusAccent(String code) {
    switch (code) {
      case 'naked_eye':
        return const Color(0xFF10B981);
      case 'optical_possible':
        return const Color(0xFFFACC15);
      case 'telescope':
        return const Color(0xFF38BDF8);
      case 'daylight':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFFEF4444);
    }
  }

  void _openFullscreenSkyModal(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        double modalUtcMins = (simUtc.hour * 60 + simUtc.minute).toDouble();
        return StatefulBuilder(
          builder: (ctx, setModal) {
            final modalUtc = DateTime.utc(
              simUtc.year,
              simUtc.month,
              simUtc.day,
              modalUtcMins.round() ~/ 60,
              modalUtcMins.round() % 60,
            );
            final subCard = ObservatoryLocalHorizonSkyCard(
              lang: lang,
              criterion: criterion,
              localityName: localityName,
              countryName: countryName,
              flag: flag,
              utcOffset: utcOffset,
              simUtc: modalUtc,
              selectedLocation: selectedLocation,
              celestial3d: celestial3d,
              onScrubUtcMinutes: (v) {
                setModal(() => modalUtcMins = v);
                onScrubUtcMinutes(v);
              },
            );
            final sky = subCard._evaluateSkyAtCurrentInstant();
            final illum = (celestial3d['illumination_pct'] as num?)?.toDouble() ?? 4.0;

            return Dialog(
              backgroundColor: const Color(0xFF060A1E),
              insetPadding: const EdgeInsets.all(14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
                side: BorderSide(color: kCyan.withOpacity(0.45)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text(flag, style: const TextStyle(fontSize: 20)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_tr('Ciel en Direct', 'Live Local Sky')} • $localityName (${sky.localHm})',
                            style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w900),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded, color: Colors.white70),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        height: 310,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _LocalHorizonSkyPainter(
                            sunAlt: sky.sunAlt,
                            sunAz: sky.sunAz,
                            moonAlt: sky.moonAlt,
                            moonAz: sky.moonAz,
                            limbTiltDeg: sky.limbTiltDeg,
                            illuminationPct: illum,
                            localHm: sky.localHm,
                            localityName: localityName,
                            lang: lang,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      sky.statusText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: subCard._statusAccent(sky.statusCode),
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Slider(
                      value: modalUtcMins.clamp(0.0, 1439.0),
                      min: 0,
                      max: 1439,
                      activeColor: kGold,
                      onChanged: (v) {
                        setModal(() => modalUtcMins = v);
                        onScrubUtcMinutes(v);
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sky = _evaluateSkyAtCurrentInstant();
    final illum = (celestial3d['illumination_pct'] as num?)?.toDouble() ?? 3.5;
    final sunsetStr = (selectedLocation['sunset'] as String?) ?? '--:--';
    final bestStr = (selectedLocation['best_time'] as String?) ?? sunsetStr;
    final moonsetStr = (selectedLocation['moonset'] as String?) ?? '--:--';

    final sunsetLocMin = _parseHmToLocalMinutes(sunsetStr);
    final bestLocMin = _parseHmToLocalMinutes(bestStr);
    final moonsetLocMin = _parseHmToLocalMinutes(moonsetStr);

    final curUtcMin = (simUtc.hour * 60 + simUtc.minute).toDouble().clamp(0.0, 1439.0);
    final curLocalMin = (((curUtcMin + utcOffset * 60.0) % 1440.0) + 1440.0) % 1440.0;
    final accent = _statusAccent(sky.statusCode);

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0A112D),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withOpacity(0.45), width: 1.2),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.55), blurRadius: 18, offset: const Offset(0, 8)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // En-tête du Simulateur de Ciel Local
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 11, 9),
            child: Row(
              children: [
                const Icon(Icons.wb_twilight_rounded, color: kGold, size: 19),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tr('CIEL LOCAL À L’HEURE EXACTE', 'EXACT-HOUR LOCAL SKY VIEW'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.5,
                        ),
                      ),
                      Text(
                        '$flag $localityName, $countryName • ${_tr('Heure locale', 'Local time')} ${sky.localHm}',
                        style: const TextStyle(color: kCyan, fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _openFullscreenSkyModal(context),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.07),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.open_in_full_rounded, color: Colors.white, size: 13),
                        const SizedBox(width: 4),
                        Text(
                          _tr('Plein ciel', 'Expand'),
                          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Fenêtre panoramique réaliste de l'horizon Ouest (inspirée de l'aperçu crépusculaire de référence)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(
                height: 196,
                width: double.infinity,
                child: CustomPaint(
                  painter: _LocalHorizonSkyPainter(
                    sunAlt: sky.sunAlt,
                    sunAz: sky.sunAz,
                    moonAlt: sky.moonAlt,
                    moonAz: sky.moonAz,
                    limbTiltDeg: sky.limbTiltDeg,
                    illuminationPct: illum,
                    localHm: sky.localHm,
                    localityName: localityName,
                    lang: lang,
                  ),
                ),
              ),
            ),
          ),

          // Verdict instantané de présence ou d'absence de la Lune dans le ciel de cette localité
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.13),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent.withOpacity(0.48)),
              ),
              child: Row(
                children: [
                  Icon(
                    sky.moonPresent ? Icons.nightlight_round : Icons.visibility_off_rounded,
                    color: accent,
                    size: 17,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      sky.statusText,
                      style: TextStyle(color: accent, fontSize: 11.2, fontWeight: FontWeight.w800, height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Raccourcis directs aux instants clés de la soirée + Curseur horaire local minute par minute
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 11),
            child: Column(
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (sunsetLocMin != null)
                        _jumpTimeChip(
                          label: '🌅 ${_tr('Coucher Soleil', 'Sunset')} ($sunsetStr)',
                          color: kGold,
                          onTap: () => onScrubUtcMinutes(_localMinToUtcMin(sunsetLocMin)),
                        ),
                      if (bestLocMin != null) ...[
                        const SizedBox(width: 6),
                        _jumpTimeChip(
                          label: '🔭 ${_tr('Heure optimale Hilal', 'Best Hilal Time')} ($bestStr)',
                          color: const Color(0xFF10B981),
                          onTap: () => onScrubUtcMinutes(_localMinToUtcMin(bestLocMin)),
                        ),
                      ],
                      if (moonsetLocMin != null) ...[
                        const SizedBox(width: 6),
                        _jumpTimeChip(
                          label: '🌙 ${_tr('Coucher Lune', 'Moonset')} ($moonsetStr)',
                          color: kCyan,
                          onTap: () => onScrubUtcMinutes(_localMinToUtcMin(moonsetLocMin)),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      '00:00',
                      style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 9.5, fontWeight: FontWeight.w700),
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3.2,
                          activeTrackColor: accent,
                          inactiveTrackColor: Colors.white12,
                          thumbColor: kGold,
                          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
                          overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                        ),
                        child: Slider(
                          value: curLocalMin.clamp(0.0, 1439.0),
                          min: 0,
                          max: 1439,
                          onChanged: (locMin) => onScrubUtcMinutes(_localMinToUtcMin(locMin.round())),
                        ),
                      ),
                    ),
                    Text(
                      '23:59',
                      style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 9.5, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _jumpTimeChip({required String label, required Color color, required VoidCallback onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: color.withOpacity(0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.45)),
        ),
        child: Text(
          label,
          style: TextStyle(color: color, fontSize: 10.2, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _LocalHorizonSkyPainter extends CustomPainter {
  final double sunAlt;
  final double sunAz;
  final double moonAlt;
  final double moonAz;
  final double limbTiltDeg;
  final double illuminationPct;
  final String localHm;
  final String localityName;
  final String lang;

  const _LocalHorizonSkyPainter({
    required this.sunAlt,
    required this.sunAz,
    required this.moonAlt,
    required this.moonAz,
    required this.limbTiltDeg,
    required this.illuminationPct,
    required this.localHm,
    required this.localityName,
    required this.lang,
  });

  static double _angDiff(double az, double centerAz) => ((az - centerAz + 540.0) % 360.0) - 180.0;

  @override
  void paint(Canvas canvas, Size size) {
    final horizonY = size.height * 0.79;

    // 1. Dégradé physique du ciel selon l'altitude solaire exacte (jour -> coucher doré -> crépuscule Hilal -> nuit étoilée)
    List<Color> skyColors;
    List<double> skyStops;
    if (sunAlt > 3.0) {
      skyColors = const [Color(0xFF0E4D92), Color(0xFF2B83CD), Color(0xFF87CEEB), Color(0xFFFFE5B4)];
      skyStops = const [0.0, 0.45, 0.80, 1.0];
    } else if (sunAlt >= -1.5) {
      skyColors = const [Color(0xFF0A1638), Color(0xFF22366B), Color(0xFFD95B26), Color(0xFFFFB732)];
      skyStops = const [0.0, 0.36, 0.72, 1.0];
    } else if (sunAlt >= -7.5) {
      // Fenêtre royale d'observation du croissant lunaire (exactement comme la référence panoramique crépusculaire)
      skyColors = const [Color(0xFF04081A), Color(0xFF102048), Color(0xFF5A2E50), Color(0xFFE85D1A), Color(0xFFFFB32C)];
      skyStops = const [0.0, 0.32, 0.58, 0.82, 1.0];
    } else if (sunAlt >= -14.0) {
      skyColors = const [Color(0xFF020410), Color(0xFF08122E), Color(0xFF1F244D), Color(0xFF7C2D12)];
      skyStops = const [0.0, 0.42, 0.78, 1.0];
    } else {
      skyColors = const [Color(0xFF01030A), Color(0xFF04091C), Color(0xFF0B1533)];
      skyStops = const [0.0, 0.55, 1.0];
    }

    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, horizonY),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: skyColors,
          stops: skyStops,
        ).createShader(Rect.fromLTWH(0, 0, size.width, horizonY)),
    );

    // Centre azimutal automatique orienté vers le secteur Lune / Coucher Ouest
    double centerAz = 270.0;
    if (moonAlt > -12.0 && sunAlt < 10.0) {
      final dsm = _angDiff(moonAz, sunAz);
      centerAz = (sunAz + dsm * 0.55 + 360.0) % 360.0;
    } else if (moonAlt > 0.0) {
      centerAz = moonAz;
    } else {
      centerAz = sunAz;
    }
    const double fovAz = 104.0; // ±52° d'azimut horizontal
    const double maxAltView = 36.0; // 0°..36° d'élévation au-dessus de l'horizon

    Offset projectSky(double az, double alt) {
      final dAz = _angDiff(az, centerAz);
      final x = size.width * (0.5 + dAz / fovAz);
      final clampedAlt = alt.clamp(-14.0, maxAltView + 8.0);
      final y = horizonY - (clampedAlt / maxAltView) * (horizonY - 14.0);
      return Offset(x, y);
    }

    // 2. Étoiles au crépuscule et la nuit
    final starOpacity = ((1.5 - sunAlt) / 8.0).clamp(0.0, 1.0);
    if (starOpacity > 0.04) {
      for (int i = 0; i < 46; i++) {
        final sx = ((i * 67 + 13) % 97) / 97.0 * size.width;
        final sy = ((i * 37 + 7) % 83) / 83.0 * (horizonY * 0.78);
        final fadeHorizon = (1.0 - sy / horizonY).clamp(0.15, 1.0);
        canvas.drawCircle(
          Offset(sx, sy),
          (i % 5 == 0) ? 1.35 : 0.8,
          Paint()..color = Colors.white.withOpacity(starOpacity * fadeHorizon * 0.85),
        );
      }
    }

    // 3. Lueur solaire directionnelle à l'azimut exact du Soleil (au-dessus ou juste sous l'horizon)
    final sunPt = projectSky(sunAz, sunAlt);
    if (sunAlt > -13.0) {
      final glowCenter = Offset(sunPt.dx.clamp(-40.0, size.width + 40.0), math.min(horizonY + 14.0, sunPt.dy));
      final glowR = size.width * (sunAlt >= -3.0 ? 0.46 : 0.34);
      final glowAlpha = ((sunAlt + 13.0) / 15.0).clamp(0.08, 0.92);
      canvas.drawCircle(
        glowCenter,
        glowR,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF3C4).withOpacity(glowAlpha * 0.88),
              const Color(0xFFFF9800).withOpacity(glowAlpha * 0.45),
              const Color(0xFFFF5722).withOpacity(0.0),
            ],
          ).createShader(Rect.fromCircle(center: glowCenter, radius: glowR)),
      );
    }
    if (sunAlt > -0.6 && sunPt.dx >= -20 && sunPt.dx <= size.width + 20) {
      canvas.drawCircle(sunPt, 11.0, Paint()..color = const Color(0xFFFFFBEB));
    }

    // 4. Lignes d'altitude (+5°, +10°, +15°, +25°) pour lecture scientifique précise
    final altLinePaint = Paint()
      ..color = Colors.white.withOpacity(0.11)
      ..strokeWidth = 0.75;
    for (final aDeg in [5.0, 10.0, 20.0, 30.0]) {
      final y = projectSky(centerAz, aDeg).dy;
      if (y > 12 && y < horizonY - 6) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), altLinePaint);
        final tp = TextPainter(
          text: TextSpan(
            text: '+${aDeg.toInt()}°',
            style: TextStyle(color: Colors.white.withOpacity(0.45), fontSize: 8.5, fontWeight: FontWeight.w700),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(6, y - tp.height - 1));
      }
    }

    // 5. Rendu réaliste du Croissant Lunaire (Hilal) à sa position exacte (Azimut, Altitude, Inclinaison des cornes)
    final moonPt = projectSky(moonAz, moonAlt);
    if (moonAlt > 0.0) {
      final clampedMoonPt = Offset(moonPt.dx.clamp(22.0, size.width - 22.0), moonPt.dy.clamp(18.0, horizonY - 10.0));
      const double mr = 13.5;

      // Halo optique délicat autour du croissant
      canvas.drawCircle(
        clampedMoonPt,
        mr * 2.1,
        Paint()
          ..shader = RadialGradient(
            colors: [
              const Color(0xFFFFF6D6).withOpacity(sunAlt > 0 ? 0.14 : 0.34),
              const Color(0xFFFFF6D6).withOpacity(0.0),
            ],
          ).createShader(Rect.fromCircle(center: clampedMoonPt, radius: mr * 2.1)),
      );

      // Disque lunaire avec lumière cendrée (earthshine) + limbe éclairé orienté vers le Soleil (`limbTiltDeg`)
      canvas.save();
      canvas.translate(clampedMoonPt.dx, clampedMoonPt.dy);
      // En coordonnées écran Canvas (+Y vers le bas), l'angle vers le Soleil est -limbTiltDeg
      canvas.rotate(-limbTiltDeg * math.pi / 180.0);

      final mRect = Rect.fromCircle(center: Offset.zero, radius: mr);
      canvas.clipPath(Path()..addOval(mRect));

      // Lumière cendrée très subtile
      canvas.drawCircle(
        Offset.zero,
        mr,
        Paint()..color = const Color(0xFF1A2542).withOpacity(sunAlt > 0 ? 0.18 : 0.52),
      );

      // Croissant éclairé (+X pointe exactement vers le Soleil après rotation)
      final frac = (illuminationPct / 100.0).clamp(0.012, 0.99);
      final litPaint = Paint()
        ..color = sunAlt > 0 ? const Color(0xFFF8FAFC).withOpacity(0.60) : const Color(0xFFFFF7D6);
      canvas.drawCircle(Offset.zero, mr, litPaint);

      // Soustraction de l'ombre sphérique pour former les cornes fines authentiques du Hilal
      final shiftX = mr * (0.18 + 1.55 * frac);
      canvas.drawCircle(
        Offset(-shiftX, 0),
        mr * 1.01,
        Paint()..color = sunAlt > 0 ? const Color(0xFF4788C7).withOpacity(0.85) : const Color(0xFF131D3B),
      );
      canvas.restore();

      // Étiquette télémétrique sous la Lune : Alt + Azimut
      final badgeTxt = '🌙 +${moonAlt.toStringAsFixed(1)}° • ${moonAz.toStringAsFixed(0)}°';
      final tpM = TextPainter(
        text: TextSpan(
          text: badgeTxt,
          style: const TextStyle(color: Color(0xFFFFF3C4), fontSize: 9.2, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final bRect = Rect.fromCenter(
        center: Offset(
          clampedMoonPt.dx.clamp(tpM.width * 0.5 + 8, size.width - tpM.width * 0.5 - 8),
          math.min(horizonY - 10, clampedMoonPt.dy + mr + 10),
        ),
        width: tpM.width + 10,
        height: tpM.height + 4,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(bRect, const Radius.circular(6)),
        Paint()..color = const Color(0xFF050918).withOpacity(0.76),
      );
      tpM.paint(canvas, Offset(bRect.left + 5, bRect.top + 2));
    }

    // 6. Sol & Silhouette réaliste d'horizon (collines, mosquée/minaret discret & lumières de ville comme la référence)
    canvas.drawRect(
      Rect.fromLTWH(0, horizonY, size.width, size.height - horizonY),
      Paint()..color = const Color(0xFF050814),
    );

    final skyline = Path()..moveTo(0, size.height)..lineTo(0, horizonY);
    final w = size.width;
    skyline
      ..lineTo(w * 0.08, horizonY - 3)
      ..lineTo(w * 0.18, horizonY - 1)
      ..lineTo(w * 0.27, horizonY - 5)
      ..lineTo(w * 0.42, horizonY - 2)
      ..lineTo(w * 0.56, horizonY - 4)
      ..lineTo(w * 0.68, horizonY - 2)
      ..lineTo(w * 0.76, horizonY - 9)
      ..lineTo(w * 0.775, horizonY - 9)
      ..lineTo(w * 0.78, horizonY - 18) // fin minaret à droite comme sur l'aperçu panoramique
      ..lineTo(w * 0.785, horizonY - 9)
      ..lineTo(w * 0.81, horizonY - 12)
      ..lineTo(w * 0.835, horizonY - 9)
      ..lineTo(w * 0.88, horizonY - 11)
      ..lineTo(w * 0.91, horizonY - 3)
      ..lineTo(w, horizonY - 5)
      ..lineTo(w, size.height)
      ..close();
    canvas.drawPath(skyline, Paint()..color = const Color(0xFF040712));

    // Petites lumières urbaines chaudes sur la ligne d'horizon au crépuscule/nuit
    if (sunAlt < 0.5) {
      for (int k = 0; k < 26; k++) {
        final lx = w * (0.04 + 0.92 * ((k * 29 + 7) % 31) / 31.0);
        final ly = horizonY + 3.0 + (k % 3) * 2.4;
        canvas.drawCircle(
          Offset(lx, ly),
          (k % 4 == 0) ? 1.3 : 0.85,
          Paint()..color = (k % 3 == 0 ? const Color(0xFFFFB74D) : const Color(0xFFFDE68A)).withOpacity(0.65),
        );
      }
    }

    // Ligne d'horizon 0° + Repères cardinaux Azimut (S, SO, O, ONO, NO)
    canvas.drawLine(
      Offset(0, horizonY),
      Offset(w, horizonY),
      Paint()
        ..color = Colors.white.withOpacity(0.24)
        ..strokeWidth = 0.9,
    );

    final isFr = lang == 'fr';
    final cardinals = [
      (90.0, 'E'),
      (135.0, 'SE'),
      (180.0, 'S'),
      (225.0, isFr ? 'SO' : 'SW'),
      (247.5, isFr ? 'OSO' : 'WSW'),
      (270.0, isFr ? 'OUEST 270°' : 'WEST 270°'),
      (292.5, isFr ? 'ONO' : 'WNW'),
      (315.0, isFr ? 'NO' : 'NW'),
      (0.0, 'N'),
    ];
    for (final c in cardinals) {
      final dAz = _angDiff(c.$1, centerAz);
      if (dAz.abs() > fovAz * 0.48) continue;
      final cx = w * (0.5 + dAz / fovAz);
      final isWest = c.$1 == 270.0;
      final tpC = TextPainter(
        text: TextSpan(
          text: c.$2,
          style: TextStyle(
            color: isWest ? kGold : Colors.white60,
            fontSize: isWest ? 9.5 : 8.8,
            fontWeight: isWest ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tpC.paint(canvas, Offset(cx - tpC.width * 0.5, size.height - tpC.height - 5));
    }

    // Si la Lune est sous l'horizon (<= 0°), affiche un repère discret sous la ligne 0° pour expliquer son absence
    if (moonAlt <= 0.0) {
      final ghostX = projectSky(moonAz, 0).dx.clamp(48.0, w - 48.0);
      final ghostTxt = isFr
          ? '🌑 Lune sous l’horizon (${moonAlt.toStringAsFixed(1)}°)'
          : '🌑 Moon below horizon (${moonAlt.toStringAsFixed(1)}°)';
      final tpG = TextPainter(
        text: TextSpan(
          text: ghostTxt,
          style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 9.5, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tpG.paint(canvas, Offset((ghostX - tpG.width * 0.5).clamp(8.0, w - tpG.width - 8.0), horizonY + 6));
    }
  }

  @override
  bool shouldRepaint(covariant _LocalHorizonSkyPainter old) {
    return old.sunAlt != sunAlt ||
        old.sunAz != sunAz ||
        old.moonAlt != moonAlt ||
        old.moonAz != moonAz ||
        old.limbTiltDeg != limbTiltDeg ||
        old.illuminationPct != illuminationPct ||
        old.localHm != localHm;
  }
}
