import QtQuick

QtObject {
    id: spring

    property real target: 0
    property real value: 0
    property real velocity: 0
    property real stiffness: 650
    property real dampingRatio: 1
    property real positionEpsilon: 0.01

    readonly property bool moving: value !== target || velocity !== 0

    function settle(): void {
        velocity = 0
        value = target
    }

    function advance(dt: real): void {
        dt = Math.min(dt, 0.05)
        if (!(dt > 0) || !moving)
            return

        const omega = Math.sqrt(stiffness)
        const alpha = dampingRatio * omega
        let cosine
        let sine
        if (dampingRatio < 1) {
            const frequency = omega * Math.sqrt((1 - dampingRatio) * (1 + dampingRatio))
            const decay = Math.exp(-alpha * dt)
            cosine = decay * Math.cos(frequency * dt)
            sine = decay * Math.sin(frequency * dt) / frequency
        } else if (dampingRatio === 1) {
            cosine = Math.exp(-alpha * dt)
            sine = dt * cosine
        } else {
            const ratioRoot = Math.sqrt((dampingRatio - 1) * (dampingRatio + 1))
            const rate = omega * ratioRoot
            // The slow root is -alpha + rate, written without cancellation.
            const slow = Math.exp(-omega * dt / (dampingRatio + ratioRoot))
            const difference = -Math.expm1(-2 * rate * dt)
            cosine = slow * (1 - difference / 2)
            sine = slow * difference / (2 * rate)
        }

        const displacement = value - target
        const nextDisplacement = cosine * displacement + sine * (velocity + alpha * displacement)
        const nextVelocity = cosine * velocity - sine * (alpha * velocity + stiffness * displacement)
        if (Math.abs(nextDisplacement) < positionEpsilon && Math.abs(nextVelocity) < 0.1) {
            velocity = 0
            value = target
        } else {
            velocity = nextVelocity
            value = target + nextDisplacement
        }
    }
}
