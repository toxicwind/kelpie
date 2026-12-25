pragma ComponentBehavior: Bound
pragma Singleton
import qs.modules.common
import Quickshell
import QtQuick

// RecursiveFallback.qml — generic recursive autonomous fallback engine.
// Every catch has its OWN nested try/catch; helpers (coerceInput / fixSyntax /
// scaffold / borrowGhas / shallowQuery) are first-class; on exhaustion it
// recurses on a smaller sub-problem or escalates. Bounded by a watchdog so it
// can never spin forever (ReAct 2210.03629 / Reflexion 2303.11366).
Singleton {
    id: root

    // Attempt a list of async-ish strategies in order. Each strategy is a
    // function returning true on success. On failure the next strategy runs
    // inside its own try/catch; the final catch self-heals input and recurses
    // with depth+1 until maxDepth, then escalates via onEscalate.
    //   strategies: [fn, fn, ...]   (each: () => bool)
    //   helpers:    { coerceInput, fixSyntax, scaffold, borrowGhas, shallowQuery }
    //   onEscalate: fn(depth) => void   (called when watchdog trips)
    function attempt(strategies, helpers = {}, onEscalate = null, maxDepth = 3, depth = 0) {
        if (depth >= maxDepth) {
            if (onEscalate) onEscalate(depth)
            return false
        }
        for (let i = 0; i < strategies.length; i++) {
            const ok = (() => {
                try {
                    return strategies[i]() === true
                } catch (e) {
                    // Catch A: self-heal the input, not the error
                    try {
                        if (helpers.coerceInput) helpers.coerceInput(e)
                        if (helpers.fixSyntax) helpers.fixSyntax(e)
                        return strategies[i]() === true
                    } catch (e2) {
                        // Catch B: borrow an external capability (GHAS / MCP)
                        try {
                            if (helpers.borrowGhas) helpers.borrowGhas(e2)
                            if (helpers.shallowQuery) helpers.shallowQuery(e2)
                            return strategies[i]() === true
                        } catch (e3) {
                            // Catch C: scaffold a helper, then retry once
                            try {
                                if (helpers.scaffold) helpers.scaffold(e3)
                                return strategies[i]() === true
                            } catch (e4) {
                                console.warn("[RecursiveFallback] strategy", i, "exhausted:", e4)
                                return false
                            }
                        }
                    }
                }
            })()
            if (ok) return true
        }
        // All strategies failed at this depth -> recurse on a smaller sub-problem
        return root.attempt(strategies, helpers, onEscalate, maxDepth, depth + 1)
    }
}
