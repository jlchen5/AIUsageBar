import Foundation

public struct ModelPriceRate: Sendable, Equatable {
    /// USD per 1,000,000 tokens
    public let inputPerMillion: Double
    public let outputPerMillion: Double
    public let cacheWritePerMillion: Double
    public let cacheReadPerMillion: Double

    public init(
        inputPerMillion: Double,
        outputPerMillion: Double,
        cacheWritePerMillion: Double? = nil,
        cacheReadPerMillion: Double? = nil
    ) {
        self.inputPerMillion = inputPerMillion
        self.outputPerMillion = outputPerMillion
        self.cacheWritePerMillion = cacheWritePerMillion ?? (inputPerMillion * 1.25)
        self.cacheReadPerMillion = cacheReadPerMillion ?? (inputPerMillion * 0.1)
    }

    public func estimateCost(for tokens: TokenBreakdown) -> Double {
        let inputCost = Double(tokens.inputTokens) / 1_000_000.0 * inputPerMillion
        let outputCost = Double(tokens.outputTokens) / 1_000_000.0 * outputPerMillion
        let cacheWriteCost = Double(tokens.cacheCreationTokens) / 1_000_000.0 * cacheWritePerMillion
        let cacheReadCost = Double(tokens.cacheReadTokens) / 1_000_000.0 * cacheReadPerMillion
        return inputCost + outputCost + cacheWriteCost + cacheReadCost
    }
}

public enum ModelPricing {
    /// Pricing table (USD per 1M tokens) for estimating local CLI spend when explicit cost is absent.
    public static func rate(for rawModelName: String) -> ModelPriceRate {
        let model = rawModelName.lowercased()

        // Anthropic Claude models
        if model.contains("claude") || model.contains("opus") || model.contains("sonnet") || model.contains("haiku") {
            if model.contains("opus-4-5") || model.contains("opus-4.5") || model.contains("opus-4-6") || model.contains("opus-4.6") {
                return ModelPriceRate(inputPerMillion: 5.0, outputPerMillion: 25.0, cacheWritePerMillion: 6.25, cacheReadPerMillion: 0.5)
            }
            if model.contains("opus") {
                return ModelPriceRate(inputPerMillion: 15.0, outputPerMillion: 75.0, cacheWritePerMillion: 18.75, cacheReadPerMillion: 1.5)
            }
            if model.contains("haiku-4") || model.contains("haiku-4.5") || model.contains("haiku-4-5") {
                return ModelPriceRate(inputPerMillion: 1.0, outputPerMillion: 5.0, cacheWritePerMillion: 1.25, cacheReadPerMillion: 0.1)
            }
            if model.contains("haiku") {
                return ModelPriceRate(inputPerMillion: 0.8, outputPerMillion: 4.0, cacheWritePerMillion: 1.0, cacheReadPerMillion: 0.08)
            }
            // Sonnet 3.5 / 3.7 / 4 / 4.5 / 4.6
            return ModelPriceRate(inputPerMillion: 3.0, outputPerMillion: 15.0, cacheWritePerMillion: 3.75, cacheReadPerMillion: 0.3)
        }

        // OpenAI models
        if model.contains("gpt-5-mini") || model.contains("gpt-5.1-mini") || model.contains("codex-mini") {
            return ModelPriceRate(inputPerMillion: 0.25, outputPerMillion: 2.0, cacheWritePerMillion: 0.25, cacheReadPerMillion: 0.025)
        }
        if model.contains("gpt-5") {
            return ModelPriceRate(inputPerMillion: 1.25, outputPerMillion: 10.0, cacheWritePerMillion: 1.25, cacheReadPerMillion: 0.125)
        }
        if model.contains("o3-mini") || model.contains("o4-mini") {
            return ModelPriceRate(inputPerMillion: 1.1, outputPerMillion: 4.4, cacheWritePerMillion: 1.1, cacheReadPerMillion: 0.275)
        }
        if model.contains("o3") {
            return ModelPriceRate(inputPerMillion: 2.0, outputPerMillion: 8.0, cacheWritePerMillion: 2.0, cacheReadPerMillion: 0.5)
        }
        if model.contains("gpt-4.1-mini") {
            return ModelPriceRate(inputPerMillion: 0.4, outputPerMillion: 1.6, cacheWritePerMillion: 0.4, cacheReadPerMillion: 0.1)
        }
        if model.contains("gpt-4.1") {
            return ModelPriceRate(inputPerMillion: 2.0, outputPerMillion: 8.0, cacheWritePerMillion: 2.0, cacheReadPerMillion: 0.5)
        }
        if model.contains("gpt-4o-mini") {
            return ModelPriceRate(inputPerMillion: 0.15, outputPerMillion: 0.6, cacheWritePerMillion: 0.15, cacheReadPerMillion: 0.075)
        }
        if model.contains("gpt-4o") {
            return ModelPriceRate(inputPerMillion: 2.5, outputPerMillion: 10.0, cacheWritePerMillion: 2.5, cacheReadPerMillion: 1.25)
        }

        // Gemini models
        if model.contains("gemini") {
            if model.contains("flash-lite") {
                return ModelPriceRate(inputPerMillion: 0.10, outputPerMillion: 0.40, cacheWritePerMillion: 0.10, cacheReadPerMillion: 0.025)
            }
            if model.contains("flash") || model.contains("hydrogen") {
                return ModelPriceRate(inputPerMillion: 0.30, outputPerMillion: 2.50, cacheWritePerMillion: 0.30, cacheReadPerMillion: 0.075)
            }
            // Gemini 2.5 Pro / 3 Pro / Carbon / Neon
            return ModelPriceRate(inputPerMillion: 1.25, outputPerMillion: 10.0, cacheWritePerMillion: 1.25, cacheReadPerMillion: 0.31)
        }

        // DeepSeek models
        if model.contains("deepseek") {
            if model.contains("reasoner") || model.contains("r1") {
                return ModelPriceRate(inputPerMillion: 0.55, outputPerMillion: 2.19, cacheWritePerMillion: 0.55, cacheReadPerMillion: 0.14)
            }
            return ModelPriceRate(inputPerMillion: 0.27, outputPerMillion: 1.10, cacheWritePerMillion: 0.27, cacheReadPerMillion: 0.07)
        }

        // Safe fallback (mid-tier model pricing)
        return ModelPriceRate(inputPerMillion: 2.0, outputPerMillion: 8.0, cacheWritePerMillion: 2.5, cacheReadPerMillion: 0.2)
    }

    public static func estimateCost(model: String, tokens: TokenBreakdown) -> Double {
        rate(for: model).estimateCost(for: tokens)
    }
}
