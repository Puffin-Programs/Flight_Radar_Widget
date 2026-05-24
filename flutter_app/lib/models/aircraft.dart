// models/aircraft.dart

import 'package:flutter/material.dart';

class Aircraft {
  final String icao24;
  final String? callsign;
  final String? tailNumber;

  // Stored as IATA codes (e.g. "EDI", "LHR") after enrichment.
  // May be ICAO (e.g. "EGPH") if the airport is not in the IATA map.
  final String? originAirport;
  final String? destinationAirport;

  final double radarX;
  final double radarY;
  final double distanceNm;
  final double bearingDeg;
  final double? altitudeFt;
  final double? headingDeg;
  final double? speedKts;
  final double? verticalRateFpm;
  final bool onGround;
  final List<(double, double)> trail;
  /// Data source confidence — set when route enrichment completes.
  /// Stored as a string to avoid importing route_enrichment everywhere.
  final String? routeSource;

  const Aircraft({
    required this.icao24,
    this.callsign,
    this.tailNumber,
    this.originAirport,
    this.destinationAirport,
    required this.radarX,
    required this.radarY,
    required this.distanceNm,
    required this.bearingDeg,
    this.altitudeFt,
    this.headingDeg,
    this.speedKts,
    this.verticalRateFpm,
    this.onGround = false,
    this.trail = const [],
    this.routeSource,
  });

  factory Aircraft.fromJson(Map<String, dynamic> json) {
    final trailRaw = (json['trail'] as List<dynamic>?) ?? [];
    final trail = trailRaw.map((p) {
      final pair = p as List<dynamic>;
      return ((pair[0] as num).toDouble(), (pair[1] as num).toDouble());
    }).toList();

    return Aircraft(
      icao24: json['icao24'] as String,
      callsign: json['callsign'] as String?,
      tailNumber: json['tail_number'] as String?,
      originAirport: json['origin_airport'] as String?,
      destinationAirport: json['destination_airport'] as String?,
      radarX: (json['radar_x'] as num).toDouble(),
      radarY: (json['radar_y'] as num).toDouble(),
      distanceNm: (json['distance_nm'] as num).toDouble(),
      bearingDeg: (json['bearing_deg'] as num).toDouble(),
      altitudeFt: (json['altitude_ft'] as num?)?.toDouble(),
      headingDeg: (json['heading_deg'] as num?)?.toDouble(),
      speedKts: (json['speed_kts'] as num?)?.toDouble(),
      verticalRateFpm: (json['vertical_rate_fpm'] as num?)?.toDouble(),
      onGround: json['on_ground'] as bool? ?? false,
      trail: trail,
    );
  }

  String get displayLabel {
    final cs = callsign?.trim();
    if (cs != null && cs.isNotEmpty) return cs;
    return icao24.toUpperCase();
  }

  String get altitudeLabel {
    if (altitudeFt == null) return '---';
    if (altitudeFt! < 100) return 'GND';
    return 'FL${(altitudeFt! / 100).round().toString().padLeft(3, '0')}';
  }

  /// Route as IATA codes, e.g. "EDI → LHR".
  /// Falls back to ICAO if airport not in map, or null if route unknown.
  String? get routeLabel {
    final o = icaoToIata(originAirport);
    final d = icaoToIata(destinationAirport);
    if (o != null && d != null) return '$o → $d';
    return null;
  }

  /// Confidence label for the route data source.
  String? get routeConfidenceLabel {
    switch (routeSource) {
      case 'adsbdb':  return 'scheduled';
      case 'adsbdb~': return 'approx';
      case 'hexdb':   return 'estimated';
      case 'opensky': return 'estimated';
      default:        return null;
    }
  }

  String? get routeConfidenceTooltip {
    switch (routeSource) {
      case 'adsbdb':
        return 'Schedule data from adsbdb.com — reliable for regular services';
      case 'adsbdb~':
        return 'Approximate — callsign suffix stripped. Low-cost carriers '
               '(EasyJet, Ryanair) rotate suffixes daily so this may be wrong';
      case 'hexdb':
        return 'Estimated from hexdb.io — treat with caution';
      case 'opensky':
        return 'Estimated from OpenSky routes — treat with caution';
      default:
        return null;
    }
  }

  // routeConfidence exposed as a string for use in radar_screen
  // 'high' | 'medium' | 'low' | null
  String? get routeConfidence {
    switch (routeSource) {
      case 'adsbdb':  return 'high';
      case 'adsbdb~': return 'medium';
      case 'hexdb':   return 'low';
      case 'opensky': return 'low';
      default:        return null;
    }
  }

  String label(LabelMode mode) {
    switch (mode) {
      case LabelMode.none:
        return '';
      case LabelMode.callsign:
        return callsign?.trim() ?? icao24;
      case LabelMode.tailNumber:
        return tailNumber ?? callsign?.trim() ?? icao24;
      case LabelMode.altitude:
        return altitudeLabel;
      case LabelMode.route:
        return routeLabel ?? callsign?.trim() ?? icao24;
      case LabelMode.callsignAndAltitude:
        return '${callsign?.trim() ?? icao24}\n$altitudeLabel';
    }
  }
}

// =========================================================
// Enumerations
// =========================================================

enum LabelMode {
  none,
  callsign,
  tailNumber,
  altitude,
  route,
  callsignAndAltitude,
}

enum RadarTheme {
  classicGreen,
  modernBlue,
  amber,
  redAlert,
  whitePhosphor,
  monochrome,
}

enum DataProvider { openSky, airLabs, mock }

// =========================================================
// ICAO → IATA conversion
// Centralised here so Aircraft.routeLabel and the detail panel
// both use the same map.
// =========================================================

/// Converts an ICAO airport code to its IATA equivalent.
/// Returns the IATA code if found, otherwise returns the original
/// ICAO code unchanged (never returns null for a non-null input).
String? icaoToIata(String? icao) {
  if (icao == null) return null;
  return _icaoIataMap[icao.trim().toUpperCase()] ?? icao;
}

const Map<String, String> _icaoIataMap = {
  // United Kingdom
  'EGLL': 'LHR', // London Heathrow
  'EGKK': 'LGW', // London Gatwick
  'EGLC': 'LCY', // London City
  'EGSS': 'STN', // London Stansted
  'EGGW': 'LTN', // London Luton
  'EGPH': 'EDI', // Edinburgh
  'EGPF': 'GLA', // Glasgow
  'EGCC': 'MAN', // Manchester
  'EGNX': 'EMA', // East Midlands
  'EGBB': 'BHX', // Birmingham
  'EGFF': 'CWL', // Cardiff
  'EGNT': 'NCL', // Newcastle
  'EGNM': 'LBA', // Leeds Bradford
  'EGHI': 'SOU', // Southampton
  'EGHH': 'BOH', // Bournemouth
  'EGTE': 'EXT', // Exeter
  'EGPD': 'ABZ', // Aberdeen
  'EGPE': 'INV', // Inverness
  'EGNS': 'IOM', // Isle of Man
  'EGJJ': 'JER', // Jersey
  'EGJB': 'GCI', // Guernsey
  'EGPO': 'SYY', // Stornoway
  'EGPB': 'LSI', // Sumburgh
  'EGEK': 'WIC', // Wick
  'EGPU': 'TRE', // Tiree
  'EGPR': 'BRR', // Barra
  'EGEO': 'OBN', // Oban
  'EGPK': 'PIK', // Glasgow Prestwick
  'EGPN': 'DND', // Dundee
  'EGQL': 'ADX', // Leuchars
  'EGYP': 'MHZ', // Mildenhall
  // Ireland
  'EIDW': 'DUB', // Dublin
  'EICK': 'ORK', // Cork
  'EINN': 'SNN', // Shannon
  'EISG': 'SXL', // Sligo
  'EIKN': 'NOC', // Knock
  'EIDL': 'CFN', // Donegal
  // Europe — Western
  'EHAM': 'AMS', // Amsterdam Schiphol
  'LFPG': 'CDG', // Paris Charles de Gaulle
  'LFPO': 'ORY', // Paris Orly
  'LFMN': 'NCE', // Nice
  'LFLY': 'LYS', // Lyon
  'LFML': 'MRS', // Marseille
  'LFBD': 'BOD', // Bordeaux
  'LFRS': 'NTE', // Nantes
  'LFBT': 'LDE', // Lourdes
  'EDDF': 'FRA', // Frankfurt
  'EDDM': 'MUC', // Munich
  'EDDB': 'BER', // Berlin Brandenburg
  'EDDH': 'HAM', // Hamburg
  'EDDS': 'STR', // Stuttgart
  'EDDL': 'DUS', // Düsseldorf
  'EDDK': 'CGN', // Cologne
  'EDDP': 'LEJ', // Leipzig
  'EDDN': 'NUE', // Nuremberg
  'LEMD': 'MAD', // Madrid Barajas
  'LEBL': 'BCN', // Barcelona
  'LEBB': 'BIO', // Bilbao
  'LEAL': 'ALC', // Alicante
  'LEMG': 'AGP', // Málaga
  'LEPA': 'PMI', // Palma de Mallorca
  'LEGR': 'GRX', // Granada
  'LEZL': 'SVQ', // Seville
  'LEVX': 'VGO', // Vigo
  'LPPT': 'LIS', // Lisbon
  'LPPR': 'OPO', // Porto
  'LPFR': 'FAO', // Faro
  'LIRF': 'FCO', // Rome Fiumicino
  'LIMC': 'MXP', // Milan Malpensa
  'LIME': 'BGY', // Milan Bergamo
  'LIPZ': 'VCE', // Venice
  'LIRN': 'NAP', // Naples
  'LICJ': 'PMO', // Palermo
  'LICC': 'CTA', // Catania
  'LOWW': 'VIE', // Vienna
  'LOWS': 'SZG', // Salzburg
  'LOWI': 'INN', // Innsbruck
  'LSZH': 'ZRH', // Zurich
  'LSGG': 'GVA', // Geneva
  'LSZB': 'BRN', // Bern
  'EBBR': 'BRU', // Brussels
  'EBCI': 'CRL', // Brussels South Charleroi
  'ELLX': 'LUX', // Luxembourg
  'ENGM': 'OSL', // Oslo Gardermoen
  'ENBR': 'BGO', // Bergen
  'ENVA': 'TRD', // Trondheim
  'ENBO': 'BOO', // Bodø
  'ENTC': 'TOS', // Tromsø
  'EKCH': 'CPH', // Copenhagen
  'EKBI': 'BLL', // Billund
  'EFHK': 'HEL', // Helsinki
  'EFTP': 'TMP', // Tampere
  'EVRA': 'RIX', // Riga
  'EYVI': 'VNO', // Vilnius
  'EETN': 'TLL', // Tallinn
  'EPWA': 'WAW', // Warsaw
  'EPKK': 'KRK', // Kraków
  'EPGD': 'GDN', // Gdańsk
  'EPWR': 'WRO', // Wrocław
  'LKPR': 'PRG', // Prague
  'LHBP': 'BUD', // Budapest
  'LZIB': 'BTS', // Bratislava
  'LJLJ': 'LJU', // Ljubljana
  'LDZA': 'ZAG', // Zagreb
  'LYBE': 'BEG', // Belgrade
  'LWSK': 'SKP', // Skopje
  'LGAV': 'ATH', // Athens
  'LGTS': 'SKG', // Thessaloniki
  'LGRP': 'RHO', // Rhodes
  'LGIR': 'HER', // Heraklion
  'LGKR': 'CFU', // Corfu
  'LTFM': 'IST', // Istanbul New Airport
  'LTBA': 'SAW', // Istanbul Sabiha Gökçen
  'LTAI': 'AYT', // Antalya
  'LTBJ': 'ADB', // Izmir
  'LTAC': 'ESB', // Ankara
  // Eastern Europe / Russia
  'UUEE': 'SVO', // Moscow Sheremetyevo
  'UUDD': 'DME', // Moscow Domodedovo
  'UUWW': 'VKO', // Moscow Vnukovo
  'ULLI': 'LED', // St Petersburg
  'UKBB': 'KBP', // Kyiv Boryspil
  // North America
  'KJFK': 'JFK', // New York JFK
  'KEWR': 'EWR', // New York Newark
  'KLGA': 'LGA', // New York LaGuardia
  'KLAX': 'LAX', // Los Angeles
  'KORD': 'ORD', // Chicago O'Hare
  'KMDW': 'MDW', // Chicago Midway
  'KATL': 'ATL', // Atlanta
  'KDFW': 'DFW', // Dallas Fort Worth
  'KMIA': 'MIA', // Miami
  'KFLL': 'FLL', // Fort Lauderdale
  'KBOS': 'BOS', // Boston
  'KSFO': 'SFO', // San Francisco
  'KIAD': 'IAD', // Washington Dulles
  'KDCA': 'DCA', // Washington Reagan
  'KBWI': 'BWI', // Baltimore
  'KPHL': 'PHL', // Philadelphia
  'KSEA': 'SEA', // Seattle
  'KDEN': 'DEN', // Denver
  'KLAS': 'LAS', // Las Vegas
  'KPHX': 'PHX', // Phoenix
  'KMSP': 'MSP', // Minneapolis
  'KDTW': 'DTW', // Detroit
  'KIAH': 'IAH', // Houston Intercontinental
  'KHOU': 'HOU', // Houston Hobby
  'KMCO': 'MCO', // Orlando
  'KTPA': 'TPA', // Tampa
  'CYYZ': 'YYZ', // Toronto Pearson
  'CYVR': 'YVR', // Vancouver
  'CYMX': 'YUL', // Montreal
  'CYYC': 'YYC', // Calgary
  'CYEG': 'YEG', // Edmonton
  'CYOW': 'YOW', // Ottawa
  'CYQB': 'YQB', // Quebec City
  'MMMX': 'MEX', // Mexico City
  'MMUN': 'CUN', // Cancún
  // Caribbean / Central America
  'MBPV': 'PLS', // Providenciales
  'MKJP': 'KIN', // Kingston
  'MUJM': 'VRA', // Varadero
  'MUHA': 'HAV', // Havana
  // South America
  'SBGR': 'GRU', // São Paulo Guarulhos
  'SBBR': 'BSB', // Brasília
  'SBGL': 'GIG', // Rio de Janeiro
  'SAEZ': 'EZE', // Buenos Aires Ezeiza
  'SEQM': 'UIO', // Quito
  'SKBO': 'BOG', // Bogotá
  'SPJC': 'LIM', // Lima
  // Middle East
  'OMDB': 'DXB', // Dubai International
  'OMDW': 'DWC', // Dubai World Central
  'OMAA': 'AUH', // Abu Dhabi
  'OTHH': 'DOH', // Doha Hamad
  'OERK': 'RUH', // Riyadh
  'OEDF': 'DMM', // Dammam
  'OEJN': 'JED', // Jeddah
  'OKBK': 'KWI', // Kuwait
  'OBBI': 'BAH', // Bahrain
  'OMAM': 'AAN', // Al Ain
  'OOMS': 'MCT', // Muscat
  'OYSN': 'SAH', // Sana'a
  'ORBI': 'BGW', // Baghdad
  'OIII': 'IKA', // Tehran
  // Asia
  'VHHH': 'HKG', // Hong Kong
  'RJTT': 'HND', // Tokyo Haneda
  'RJAA': 'NRT', // Tokyo Narita
  'RKSI': 'ICN', // Seoul Incheon
  'RKSS': 'GMP', // Seoul Gimpo
  'WSSS': 'SIN', // Singapore Changi
  'WMKK': 'KUL', // Kuala Lumpur
  'VTBS': 'BKK', // Bangkok Suvarnabhumi
  'VTBD': 'DMK', // Bangkok Don Mueang
  'VVTS': 'SGN', // Ho Chi Minh City
  'VVNB': 'HAN', // Hanoi
  'WIII': 'CGK', // Jakarta
  'RPLL': 'MNL', // Manila
  'VIDP': 'DEL', // Delhi
  'VABB': 'BOM', // Mumbai
  'VOMM': 'MAA', // Chennai
  'VOBL': 'BLR', // Bengaluru
  'VECC': 'CCU', // Kolkata
  'VGZR': 'DAC', // Dhaka
  'VCBI': 'CMB', // Colombo
  'OPKC': 'KHI', // Karachi
  'OPLA': 'LHE', // Lahore
  'VQPR': 'PBH', // Thimphu/Paro
  'ZSPD': 'PVG', // Shanghai Pudong
  'ZBAA': 'PEK', // Beijing Capital
  'ZGSZ': 'SZX', // Shenzhen
  'ZGGG': 'CAN', // Guangzhou
  'ZUUU': 'CTU', // Chengdu
  'ZUCK': 'CKG', // Chongqing
  'ZLXY': 'XIY', // Xi'an
  'ZPPP': 'KMG', // Kunming
  // Oceania
  'YSSY': 'SYD', // Sydney
  'YMML': 'MEL', // Melbourne
  'YBBN': 'BNE', // Brisbane
  'YPPH': 'PER', // Perth
  'YPAD': 'ADL', // Adelaide
  'NZAA': 'AKL', // Auckland
  'NZWN': 'WLG', // Wellington
  'NZCH': 'CHC', // Christchurch
  // Africa
  'FAOR': 'JNB', // Johannesburg
  'FACT': 'CPT', // Cape Town
  'FALE': 'DUR', // Durban
  'HECA': 'CAI', // Cairo
  'HAAB': 'ADD', // Addis Ababa
  'DNMM': 'LOS', // Lagos
  'DTTA': 'TUN', // Tunis
  'GMMN': 'CMN', // Casablanca
  'DAAG': 'ALG', // Algiers
};
