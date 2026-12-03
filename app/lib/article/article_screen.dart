import 'package:material_ui/material_ui.dart';

import '../feed/feed_controller.dart';
import '../feed/image_viewer.dart';
import '../feed/note_content.dart';
import '../feed/note_view.dart';
import '../viewer.dart';
import 'markdown_view.dart';

/// A NIP-23 article in full: the feed only shows its summary.
class ArticleScreen extends StatelessWidget {
  const ArticleScreen({
    super.key,
    required this.item,
    required this.viewer,
    this.onAuthorTap,
    this.onShared,
  });

  final FeedItem item;
  final Viewer viewer;
  final ValueChanged<FeedItem>? onAuthorTap;
  final ValueChanged<FeedItem>? onShared;

  @override
  Widget build(BuildContext context) {
    final content = item.content;
    final cover = content.media
        .where((media) => media.type == MediaType.image)
        .firstOrNull;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Align(
                alignment: AlignmentDirectional.centerStart,
                child: BackButton(color: Colors.white),
              ),
              if (cover != null) ...[
                GestureDetector(
                  onTap: () => openImages(context, [cover.url]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image(
                      image: feedImage(context, cover.url),
                      fit: BoxFit.fitWidth,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
              if (content.title case final title?) ...[
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              AuthorRow(
                item: item,
                viewer: viewer,
                onTap: onAuthorTap,
                onShared: onShared,
              ),
              const Divider(color: Colors.white24, height: 32),
              MarkdownView(
                markdown: item.event.content,
                mentioned: item.mentioned,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
