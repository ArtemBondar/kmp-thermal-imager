# Thermometry validation preparation

## Purpose and current limits

The candidate lower plane contains uncalibrated codes. The APK contains several thermometry paths, but the path and parameters used by this camera have not been established. Neither a native AVFoundation buffer nor the existing converted recording has been proven byte-identical to the USB payload. No code-to-temperature conversion is authorized for product use on this evidence.

## Controlled comparison protocol

1. Record the camera identity, firmware if actually observable, host and OS, capture format, pixel format, dimensions, byte order, row stride, and any transformation between capture and analysis. Keep original frames and timestamps; distinguish native and converted buffers. Do not overwrite source recordings.
2. Record target type and independently measured reference temperature, reference instrument and its uncertainty, emissivity and reflected/ambient conditions where known, distance, viewing angle, and any settings actually visible in the original application. Mark unknown fields unknown.
3. Use several stable, spatially uniform targets spanning the intended operating range. For each target record multiple frames after observed stabilization, retaining the full raw frames and their times. Include repeat observations at the same target and at least one held-out target or session. Do not use a fixed warm-up delay as a validity criterion.
4. When available, capture the original application's displayed reading, exact measurement location and time, and settings for the same target. Separately capture the candidate sensor codes at the corresponding location. If captures are sequential, record the interval and establish target stability; do not claim frame-level correspondence.
5. Determine the actual APK call path and required calibration inputs before evaluating candidate conversions. Compare against independent reference observations and held-out samples, report residuals and uncertainty, and establish an acceptable tolerance before enabling thermometry. Agreement with the original application alone does not establish absolute accuracy.

Physical targets, a reference instrument and access to the original application are needed for this experiment. Their absence does not prevent continued APK and payload analysis. No vendor-specific commands or firmware changes are part of this protocol.
