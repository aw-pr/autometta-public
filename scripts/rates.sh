#!/usr/bin/env bash
# Autometta's cost-estimation rate table in USD per million tokens.
# Cache-write pricing snapshot: 17 December 2026 (see docs/cost-log.md).
#
# Four mappings live here:
#   1. tier_for_identity  — an agent identity string -> capability tier
#      (T1 / T2 / T4), matching the agent-orchestrator skill's tier table.
#   2. rate_for_model     — a model id -> "INPUT CACHED OUTPUT" USD per million
#      tokens. The primary rate: models sharing a tier do not share a price
#      (Opus 5.5 is $4/$20, Opus 5 $5/$25, GPT-6.1 Sol $2/$10).
#   3. rate_for_tier      — a tier -> the same triple, used only for a model
#      rate_for_model does not list.
#   4. write_rates_for_model — an exact model id -> "SHORT LONG" cache-write
#      rates, used by the duration-aware pricing helper.
#
# rate_for_model mirrors the pricing block of mcp-hub's config/models.json;
# keep the two in step when a price moves.
#
# Cached-input rates apply to cache reads. Legacy cost_usd_est treats all
# writes as base input. Duration-aware pricing applies the write rates where
# model and duration are known. Reconcile estimates against provider bills.
#
# bash 3.2 compatible: case statements only, no associative arrays.

# Map a worker/verifier identity string to a capability tier.
#
# Tiers follow skills/agent-orchestrator/SKILL.md:
#   T0 - frontier-above-Opus (Claude Fable 5) - opt-in per card only
#   T1 - frontier reasoning (Opus, GPT Sol, Gemini Pro)
#   T2 - workhorse         (Sonnet, legacy GPT Terra)
#   T4 - light             (Haiku, GPT Luna)
#   T5 - local weights     (Codex GPT-OSS 120B, on-machine Ollama) - $0 explicit
# T0 was previously reserved for the orchestrator's own main session, which is
# not a dispatched role and is not costed here. It now labels the opt-in Fable
# tier, the sole dispatched role above Opus; no existing identity resolves to it.
# T5 exists so a local identity gets an explicit $0 row rather than falling
# through to the T2 default below, which would cost a free dispatch at the
# $3/M workhorse rate: a local run's own point is that it does not do that.
# Falls back to T2 when no tier marker matches, so an unknown identity is
# costed at the workhorse rate rather than silently free.
tier_for_identity() {
  local identity="$1"
  # Both forms are matched: the human identity string ("Claude Fable 5")
  # and the raw model id ("claude-fable-5"), because the advisor tier is
  # resolved from the model id emitted on verify-sdk's `advisor:` line.
  case "$identity" in
    *Fable*|*fable*)   printf 'T0\n' ;;
    *GPT-6.3\ Astra*|*gpt-6.3-astra*|*gpt-6-3-astra@local*) printf 'T0\n' ;;
    *GPT-6.2\ Astra*|*gpt-6.2-astra*|*gpt-6-2-astra@local*) printf 'T0\n' ;;
    *GPT-6.2\ Sol*|*gpt-6.2-sol*|*gpt-6-2-sol@local*) printf 'T1\n' ;;
    *GPT-6\ Astra*|*gpt-6-astra*) printf 'T0\n' ;;
    *GPT-6.1\ Sol*|*gpt-6.1-sol*|*gpt-6-1-sol@local*|*GPT-6\ Sol*|*gpt-6-sol*) printf 'T1\n' ;;
    *GPT-6\ Luna*|*gpt-6-luna*) printf 'T4\n' ;;
    *Opus*|*opus*)     printf 'T1\n' ;;
    *GPT-5.6\ Sol*|*gpt-5.6-sol*) printf 'T1\n' ;;
    *Gemini\ Pro*)     printf 'T1\n' ;;
    *Haiku*|*haiku*)   printf 'T4\n' ;;
    *GPT-5.6\ Luna*|*gpt-5.6-luna*) printf 'T4\n' ;;
    *mini*)            printf 'T4\n' ;;
    *Flash*|*flash*)   printf 'T4\n' ;;
    *GPT-OSS*|*gpt-oss*) printf 'T5\n' ;;
    *Llama*|*llama*)   printf 'T5\n' ;;
    *Sonnet*|*sonnet*) printf 'T2\n' ;;
    *GPT-5.6\ Terra*|*gpt-5.6-terra*) printf 'T2\n' ;;
    *GPT-5*|*gpt-5*|*Codex*|*codex*) printf 'T2\n' ;;
    *)                 printf 'T2\n' ;;
  esac
}

# Print "INPUT CACHED OUTPUT" USD per one million tokens for a model id, or
# nothing when the model is not listed, so the caller falls back to its tier.
rate_for_model() {
  case "$1" in
    # Claude API reference cached on 3 November 2026.
    claude-fable-5-2)                      printf '8.0 0.20 40.0\n' ;;
    claude-fable-5-1)                      printf '10.0 0.25 50.0\n' ;;
    claude-fable-5)                        printf '10.0 1.0 50.0\n' ;;
    claude-opus-5-6|claude-opus-5-5)       printf '4.0 0.2 20.0\n' ;;
    claude-opus-5|claude-opus-4-8|claude-opus-4-7) printf '5.0 0.5 25.0\n' ;;
    claude-sonnet-5-6|claude-sonnet-5-5|claude-sonnet-5) printf '2.0 0.2 10.0\n' ;;
    claude-sonnet-4-6)                     printf '3.0 0.3 15.0\n' ;;
    claude-haiku-4-5|claude-haiku-4-5-20251001) printf '1.0 0.1 5.0\n' ;;
    gpt-6.3-astra|gpt-6.2-astra)           printf '8.0 0.4 40.0\n' ;;
    gpt-6.2-sol)                           printf '2.0 0.1 10.0\n' ;;
    gpt-6-astra)                           printf '10.0 1.0 50.0\n' ;;
    gpt-6.1-sol)                           printf '2.0 0.1 10.0\n' ;;
    gpt-6-sol)                             printf '2.0 0.2 10.0\n' ;;
    gpt-6-luna)                            printf '0.1 0.01 0.5\n' ;;
    gpt-5.6-sol)                           printf '5.0 0.5 30.0\n' ;;
    gpt-5.6-terra)                         printf '2.0 0.2 12.0\n' ;;
    gpt-5.6-luna)                          printf '0.2 0.02 1.2\n' ;;
    *)                                     printf '' ;;
  esac
}

# Print "SHORT LONG" USD per million cache-write tokens for an exact model ID.
# Short/long durations are 5m/1h for Claude and 30m/12h for OpenAI.
write_rates_for_model() {
  case "$1" in
    claude-opus-5-6|claude-opus-5-5)     printf '5.0 8.0\n' ;;
    claude-sonnet-5-6|claude-sonnet-5-5) printf '2.5 4.0\n' ;;
    claude-fable-5-2)  printf '10.0 16.0\n' ;;
    gpt-6.2-sol)       printf '2.5 5.0\n' ;;
    gpt-6.3-astra)     printf '10.0 20.0\n' ;;
    *)                printf '' ;;
  esac
}

# Print "INPUT CACHED OUTPUT" USD per one million tokens for a tier.
# Unknown tiers fall back to the T2 row.
rate_for_tier() {
  local tier="$1"
  case "$tier" in
    T0) printf '10.0 1.0 50.0\n' ;;
    T1) printf '5.0 0.5 25.0\n' ;;
    T2) printf '3.0 0.3 15.0\n' ;;
    T4) printf '1.0 0.1 5.0\n' ;;
    T5) printf '0.0 0.0 0.0\n' ;;
    *)  printf '3.0 0.3 15.0\n' ;;
  esac
}
