// Abstract AI lunch recommendation seam so BYO Gemini keys and future
// hosted AI assistant backends share one validated contract.
import 'gemini.dart';

/// Validated result of a lunch recommendation pass.
class LunchRecommendation {
  final Map<String, String> orders;
  final String summary;
  final bool usedAi;

  const LunchRecommendation({
    required this.orders,
    required this.summary,
    required this.usedAi,
  });
}

/// Pluggable backend for AI lunch picks (e.g. BYO Gemini API key or a hosted
/// Strakaláři AI subscription service).
abstract interface class AiLunchAdvisor {
  Future<LunchRecommendation> recommend(
    Map<Object?, Object?> foodData,
    String preferences, {
    String language = 'cs',
    Set<int> avoidedAllergens = const {},
    Iterable<String> blacklist = const [],
    Map<String, String> soups = const {},
    bool allowFallback = true,
  });
}

/// Default BYO-key Gemini implementation backed by [recommendLunches].
class GeminiLunchAdvisor implements AiLunchAdvisor {
  final String apiKey;
  final String model;
  final Duration timeout;
  final int retries;
  final GeminiTransport? transport;

  const GeminiLunchAdvisor({
    required this.apiKey,
    this.model = defaultGeminiModel,
    this.timeout = const Duration(seconds: 30),
    this.retries = 2,
    this.transport,
  });

  @override
  Future<LunchRecommendation> recommend(
    Map<Object?, Object?> foodData,
    String preferences, {
    String language = 'cs',
    Set<int> avoidedAllergens = const {},
    Iterable<String> blacklist = const [],
    Map<String, String> soups = const {},
    bool allowFallback = true,
  }) async {
    final (summary, orders) = await recommendLunches(
      foodData,
      preferences,
      apiKey,
      model: model,
      language: language,
      avoidedAllergens: avoidedAllergens,
      blacklist: blacklist,
      soups: soups,
      timeout: timeout,
      retries: retries,
      allowFallback: allowFallback,
      transport: transport,
    );
    final usedAi = apiKey.trim().isNotEmpty &&
        orders.isNotEmpty &&
        !summary.startsWith('Lokální') &&
        !summary.startsWith('Local ');
    return LunchRecommendation(
      orders: orders,
      summary: summary,
      usedAi: usedAi,
    );
  }
}
