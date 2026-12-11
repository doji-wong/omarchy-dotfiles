//@ pragma UseQApplication

import Quickshell
import QtQuick
import "core"
import "modules" as SoundcoreModuleBundle
// Quickshell's virtual filesystem scanner follows declared directory imports,
// not arbitrary Loader URLs. Keep only the active V3 bundle registered at startup.
import "variants/V3" as V3Bundle

ShellRoot {
    id: root

    StateService {
        id: variantState
    }

    VariantHost {
        id: variantHost
        stateService: variantState
        v3Source: Qt.resolvedUrl("variants/V3/VariantRoot.qml")
    }

    IpcRouter {
        variantHost: variantHost
    }
}
