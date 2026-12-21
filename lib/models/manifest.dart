/// The manifest has a format number this app cannot read.
class UnsupportedManifestSchema implements Exception {
  const UnsupportedManifestSchema(this.schema);

  /// The value found in the `schema` field.
  final Object schema;

  @override
  String toString() => 'UnsupportedManifestSchema: $schema';
}

/// One file the manifest points at: the catalog, the image pack, the quick
/// scan vectors or model, the sponsors list or the scene pack.
class ManifestFile {
  const ManifestFile({
    required this.url,
    required this.sha256,
    this.bytes,
    this.version,
  });

  /// Reads one `files` entry. Throws a [FormatException] if `url` or `sha256`
  /// is missing or `sha256` is not 64 hexadecimal digits.
  factory ManifestFile.fromJson(Map<String, dynamic> json) {
    final url = json['url'];
    final hash = json['sha256'];
    if (url is! String || url.isEmpty) {
      throw const FormatException('Manifest file has no "url"');
    }
    if (hash is! String || !_hex.hasMatch(hash)) {
      throw const FormatException('Manifest file has no valid "sha256"');
    }
    final bytes = json['bytes'];
    final version = json['version'];
    return ManifestFile(
      url: url,
      sha256: hash.toLowerCase(),
      bytes: bytes is int && bytes >= 0 ? bytes : null,
      version: version is int ? version : null,
    );
  }

  static final RegExp _hex = RegExp(r'^[0-9a-fA-F]{64}$');

  /// Relative to the manifest URL, or absolute.
  final String url;

  /// Lower-case hexadecimal SHA-256 of the file.
  final String sha256;

  /// Size of the file, if the manifest says (the image pack does).
  final int? bytes;

  /// Version of the file, if the manifest says (the image pack does).
  final int? version;

  Map<String, dynamic> toJson() => {
    'url': url,
    'sha256': sha256,
    'bytes': ?bytes,
    'version': ?version,
  };
}

/// `manifest.json`, which sits next to the catalog (`docs/SPEC.md`, section 6).
class Manifest {
  const Manifest({
    this.schema = 1,
    required this.version,
    this.updated,
    this.imagesEnabled = true,
    required this.catalog,
    this.images,
    this.vectors,
    this.model,
    this.sponsors,
    this.scenes,
  });

  /// Throws [UnsupportedManifestSchema] for an unknown `schema` and a
  /// [FormatException] if the catalog entry is missing or bad. A bad `images`
  /// entry reads as no image pack, so it never blocks a catalog update. A
  /// missing `images_enabled` reads as `true`. Unknown fields are ignored.
  factory Manifest.fromJson(Map<String, dynamic> json) {
    final Object schema = json['schema'] ?? 1;
    if (schema != 1) throw UnsupportedManifestSchema(schema);
    final files = json['files'];
    if (files is! Map<String, dynamic>) {
      throw const FormatException('Manifest "files" is missing');
    }
    final catalog = files['catalog'];
    if (catalog is! Map<String, dynamic>) {
      throw const FormatException('Manifest has no catalog file');
    }
    final version = json['version'];
    final updated = json['updated'];
    final enabled = json['images_enabled'];
    return Manifest(
      version: version is int ? version : 0,
      updated: updated is String ? updated : null,
      imagesEnabled: enabled is bool ? enabled : true,
      catalog: ManifestFile.fromJson(catalog),
      images: _images(files['images']),
      vectors: _optional(files['vectors']),
      model: _optional(files['model']),
      sponsors: _optional(files['sponsors']),
      scenes: _images(files['scenes']),
    );
  }

  /// The image pack or scene pack entry. Without a `version` it is not
  /// usable, because an update is offered by comparing versions.
  static ManifestFile? _images(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      final file = ManifestFile.fromJson(json);
      return file.version == null ? null : file;
    } on FormatException {
      return null;
    }
  }

  /// A file that is not needed to read the catalog (quick scan vectors and
  /// model). A bad entry reads as absent, so it never blocks a catalog update.
  static ManifestFile? _optional(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return ManifestFile.fromJson(json);
    } on FormatException {
      return null;
    }
  }

  final int schema;

  /// The data version, which goes up on every publish.
  final int version;

  /// The publish date as text, like `2026-12-02`.
  final String? updated;

  /// The kill switch: false hides every catalog image.
  final bool imagesEnabled;
  final ManifestFile catalog;

  /// The image pack, or null if the manifest names none.
  final ManifestFile? images;

  /// The quick scan vectors (`catalog.vec`) of this catalog, or null. Old
  /// manifests have none. The vectors go with [model]: both or neither.
  final ManifestFile? vectors;

  /// The quick scan model (`model.tflite`), or null.
  final ManifestFile? model;

  /// The names on the "Thank you, sponsors" page (`sponsors.json`), or null.
  /// Not needed for anything else, so a bad entry reads as absent.
  final ManifestFile? sponsors;

  /// The free scene pack (`scenes.<sha12>.pack`), or null. Optional like the
  /// image pack and versioned the same way; a bad entry reads as absent. An
  /// app from before the scene pack ignores the key.
  final ManifestFile? scenes;

  Map<String, dynamic> toJson() => {
    'schema': schema,
    'version': version,
    'updated': ?updated,
    'images_enabled': imagesEnabled,
    'files': {
      'catalog': catalog.toJson(),
      'images': ?images?.toJson(),
      'vectors': ?vectors?.toJson(),
      'model': ?model?.toJson(),
      'sponsors': ?sponsors?.toJson(),
      'scenes': ?scenes?.toJson(),
    },
  };
}
