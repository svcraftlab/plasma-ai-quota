.pragma library
.import "ResetPresentation.js" as ResetPresentation

// Fixed lanes prevent a missing window from borrowing the other one's value.
function windows(providers, showUsed, providerID) {
    var selected = providerID === undefined ? "codex" : providerID;
    var rows = [];
    if (Array.isArray(providers)) {
        for (var i = 0; i < providers.length; ++i) {
            if (providers[i] && providers[i].provider === selected) {
                rows = Array.isArray(providers[i].rows) ? providers[i].rows : [];
                break;
            }
        }
    }
    return ["primary", "secondary"].map(function(lane) {
        var row = null;
        for (var index = 0; index < rows.length; ++index) {
            if (rows[index] && rows[index].lane === lane) {
                row = rows[index];
                break;
            }
        }
        var known = !!row && row.hasPercent === true
            && typeof row.usedPercent === "number" && isFinite(row.usedPercent);
        var used = known ? Math.max(0, Math.min(100, row.usedPercent)) : 0;
        // Share the popup's date validation, but never render malformed dates
        // or free-form CLI descriptions as a taskbar countdown.
        var reset = ResetPresentation.parts(row, 0, true);
        return {
            lane: lane,
            known: known,
            percent: known ? (showUsed ? used : 100 - used) : 0,
            resetsAt: reset.kind === "absolute" ? new Date(reset.timestampMs).toISOString() : ""
        };
    });
}

function dimension(value, fallback, minimum, maximum) {
    return typeof value === "number" && isFinite(value)
        ? Math.round(Math.max(minimum, Math.min(maximum, value))) : fallback;
}
