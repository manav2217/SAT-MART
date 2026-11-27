import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sat_core/sat_core.dart';

import '../widgets/status_views.dart';
import '../store.dart';

import '../widgets/cart_bar.dart';
import '../widgets/item_card.dart';

/// Items of a category, or search results. Loads more on scroll.
class ItemListScreen extends StatefulWidget {
  final String title;
  final String? categoryId;
  final bool searchMode;
  const ItemListScreen(
      {super.key,
      required this.title,
      this.categoryId,
      this.searchMode = false});

  @override
  State<ItemListScreen> createState() => _ItemListScreenState();
}

class _ItemListScreenState extends State<ItemListScreen> {
  static const _page = 40;
  final _scroll = ScrollController();
  final List<Item> _items = [];
  String _query = '';
  bool _loading = false;
  bool _hasMore = true;
  int _generation = 0;
  Object? _error;
  Timer? _debounce;
  int? _seenVersion;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) {
        _load();
      }
    });
    if (!widget.searchMode) _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) {
      _generation++;
      _items.clear();
      _hasMore = true;
      _loading = false;
    }
    if (_loading || !_hasMore) return;
    if (widget.searchMode && _query.trim().length < 2) {
      setState(() {});
      return;
    }
    final gen = _generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await CatalogApi.items(
        categoryId: widget.categoryId,
        search: widget.searchMode ? _query : null,
        offset: _items.length,
        limit: _page,
      );
      if (!mounted || gen != _generation) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length == _page;
      });
    } catch (e) {
      if (mounted && gen == _generation) {
        setState(() => _error = e);
        reportIfOffline(context, e);
      }
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  void _onSearch(String q) {
    _query = q;
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 350), () => _load(reset: true));
  }

  @override
  Widget build(BuildContext context) {
    final version = context.watch<StoreState>().catalogVersion;
    if (_seenVersion == null) {
      _seenVersion = version;
    } else if (version != _seenVersion) {
      _seenVersion = version;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
    }
    Widget body;
    if (_error != null && _items.isEmpty) {
      body = ErrorRetry(error: _error!, onRetry: () => _load(reset: true));
    } else if (_items.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_items.isEmpty) {
      body = Center(
        child: Text(widget.searchMode && _query.trim().length < 2
            ? 'Type at least 2 letters'
            : 'No items found'),
      );
    } else {
      body = ItemGrid(_items, controller: _scroll);
    }

    return Scaffold(
      appBar: AppBar(
        title: widget.searchMode
            ? TextField(
                autofocus: true,
                onChanged: _onSearch,
                decoration: const InputDecoration(
                  hintText: 'Search by name, brand or barcode',
                  border: InputBorder.none,
                ),
              )
            : Text(widget.title),
      ),
      bottomNavigationBar: const CartBar(),
      body: Column(children: [const OfflineBanner(), Expanded(child: body)]),
    );
  }
}
