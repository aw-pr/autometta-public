"""List-price estimate shared by the dispatch ledger and session receipts."""


def estimate_usd(tokens, rates):
    fresh, cached, output = tokens
    input_rate, cached_rate, output_rate = rates
    return (fresh * input_rate + cached * cached_rate + output * output_rate) / 1_000_000.0
