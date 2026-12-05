/* Build: cc -std=c11 -Wall -Wextra -o usb_diagnostic scripts/usb_diagnostic.c $(pkg-config --cflags --libs libusb-1.0 libuvc) */
#include <libusb.h>
#include <libuvc/libuvc.h>
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define VID 0x0bda
#define PID 0x5840

static void hex(const uint8_t *p, size_t n) {
    for (size_t i = 0; i < n; ++i) printf("%02x", p[i]);
}
static void extra(const unsigned char *p, int n) {
    printf(" extra=");
    if (n > 0) hex(p, (size_t)n); else printf("(none)");
    putchar('\n');
}
static void usb_device(libusb_device *dev, const struct libusb_device_descriptor *d) {
    printf("USB bus=%u address=%u VID=%04x PID=%04x USB=%04x device=%04x class=%02x/%02x/%02x configurations=%u\n",
           libusb_get_bus_number(dev), libusb_get_device_address(dev), d->idVendor, d->idProduct,
           d->bcdUSB, d->bcdDevice, d->bDeviceClass, d->bDeviceSubClass, d->bDeviceProtocol, d->bNumConfigurations);
    libusb_device_handle *h = NULL;
    int rc = libusb_open(dev, &h);
    if (rc == 0) {
        const uint8_t indices[] = {d->iManufacturer, d->iProduct, d->iSerialNumber};
        const char *names[] = {"manufacturer", "product", "serial"};
        for (size_t i = 0; i < 3; ++i) if (indices[i]) {
            unsigned char buf[256];
            int n = libusb_get_string_descriptor_ascii(h, indices[i], buf, sizeof(buf));
            if (n >= 0) printf("  %s=%.*s\n", names[i], n, buf);
            else printf("  %s unavailable: %s\n", names[i], libusb_error_name(n));
        }
        libusb_close(h);
    } else printf("  USB strings unavailable: %s\n", libusb_error_name(rc));
    for (uint8_t c = 0; c < d->bNumConfigurations; ++c) {
        struct libusb_config_descriptor *cfg = NULL;
        rc = libusb_get_config_descriptor(dev, c, &cfg);
        if (rc < 0) { printf("  configuration %u unavailable: %s\n", c, libusb_error_name(rc)); continue; }
        printf("  configuration value=%u attributes=%02x max_power_units=%u", cfg->bConfigurationValue, cfg->bmAttributes, cfg->MaxPower);
        extra(cfg->extra, cfg->extra_length);
        for (uint8_t i = 0; i < cfg->bNumInterfaces; ++i) {
            const struct libusb_interface *iface = &cfg->interface[i];
            for (int a = 0; a < iface->num_altsetting; ++a) {
                const struct libusb_interface_descriptor *alt = &iface->altsetting[a];
                printf("    interface=%u alternate=%u class=%02x/%02x/%02x endpoints=%u", alt->bInterfaceNumber, alt->bAlternateSetting, alt->bInterfaceClass, alt->bInterfaceSubClass, alt->bInterfaceProtocol, alt->bNumEndpoints);
                extra(alt->extra, alt->extra_length);
                for (uint8_t e = 0; e < alt->bNumEndpoints; ++e) {
                    const struct libusb_endpoint_descriptor *ep = &alt->endpoint[e];
                    printf("      endpoint=%02x attributes=%02x max_packet=%u interval=%u", ep->bEndpointAddress, ep->bmAttributes, ep->wMaxPacketSize, ep->bInterval);
                    extra(ep->extra, ep->extra_length);
                }
            }
        }
        libusb_free_config_descriptor(cfg);
    }
}
static void uvc_details(uvc_device_handle_t *h) {
    printf("  libuvc UVC version=%04x\n", uvc_get_spec_version(h));
    for (const uvc_extension_unit_t *x = uvc_get_extension_units(h); x; x = x->next) {
        printf("  extension unit=%u GUID-bytes=", x->bUnitID); hex(x->guidExtensionCode, 16);
        printf(" controls=%016llx\n", (unsigned long long)x->bmControls);
    }
    for (const uvc_format_desc_t *f = uvc_get_format_descs(h); f; f = f->next) {
        printf("  format index=%u subtype=%u GUID/format-bytes=", f->bFormatIndex, f->bDescriptorSubtype);
        hex(f->guidFormat, 16); printf(" bits/flags=%u\n", f->bBitsPerPixel);
        for (const uvc_frame_desc_t *fr = f->frame_descs; fr; fr = fr->next) {
            printf("    frame index=%u size=%ux%u max_bytes=%u default_interval_100ns=%u", fr->bFrameIndex, fr->wWidth, fr->wHeight, fr->dwMaxVideoFrameBufferSize, fr->dwDefaultFrameInterval);
            if (fr->bFrameIntervalType && fr->intervals) {
                printf(" intervals_100ns=");
                for (unsigned i = 0; i < fr->bFrameIntervalType; ++i) printf("%s%u", i ? "," : "", fr->intervals[i]);
            } else printf(" interval_range_100ns=%u..%u step=%u", fr->dwMinFrameInterval, fr->dwMaxFrameInterval, fr->dwFrameIntervalStep);
            putchar('\n');
        }
    }
}
static int number(const char *s) {
    char *end; errno = 0; long v = strtol(s, &end, 10);
    return errno || !*s || *end || v <= 0 || v > INT_MAX ? 0 : (int)v;
}
static int capture(uvc_device_handle_t *h, char **a) {
    enum uvc_frame_format fmt;
    if (!strcmp(a[0], "yuyv")) fmt = UVC_FRAME_FORMAT_YUYV;
    else if (!strcmp(a[0], "uyvy")) fmt = UVC_FRAME_FORMAT_UYVY;
    else if (!strcmp(a[0], "mjpeg")) fmt = UVC_FRAME_FORMAT_MJPEG;
    else { fprintf(stderr, "format must be uyvy, yuyv or mjpeg\n"); return 1; }
    int width = number(a[1]), height = number(a[2]), fps = number(a[3]), count = number(a[4]);
    if (!width || !height || !fps || !count) { fprintf(stderr, "width, height, fps and count must be positive integers\n"); return 1; }
    uvc_stream_ctrl_t ctrl;
    uvc_error_t rc = uvc_get_stream_ctrl_format_size(h, &ctrl, fmt, width, height, fps);
    if (rc < 0) { fprintf(stderr, "UVC mode negotiation: %s\n", uvc_strerror(rc)); return 1; }
    uvc_stream_handle_t *stream = NULL;
    rc = uvc_stream_open_ctrl(h, &stream, &ctrl);
    if (rc < 0) { fprintf(stderr, "UVC stream open: %s\n", uvc_strerror(rc)); return 1; }
    rc = uvc_stream_start(stream, NULL, NULL, 0);
    if (rc < 0) { fprintf(stderr, "UVC stream start: %s\n", uvc_strerror(rc)); uvc_stream_close(stream); return 1; }
    int result = 0;
    for (int i = 0; i < count; ++i) {
        uvc_frame_t *frame = NULL;
        rc = uvc_stream_get_frame(stream, &frame, 5000000); /* Five-second per-frame timeout. */
        if (rc < 0 || !frame) { fprintf(stderr, "frame %d unavailable: %s\n", i, rc < 0 ? uvc_strerror(rc) : "timeout"); result = 1; break; }
        char path[4096];
        int n = snprintf(path, sizeof(path), "%s/frame-%06d.bin", a[5], i);
        if (n < 0 || (size_t)n >= sizeof(path)) { fprintf(stderr, "output path too long\n"); result = 1; break; }
        FILE *out = fopen(path, "wx");
        if (!out) { perror(path); result = 1; break; }
        size_t written = fwrite(frame->data, 1, frame->data_bytes, out);
        int close_error = fclose(out);
        if (written != frame->data_bytes || close_error) { fprintf(stderr, "failed writing %s\n", path); result = 1; break; }
        printf("  saved %s bytes=%zu sequence=%u width=%u height=%u format=%d step=%zu\n", path, frame->data_bytes, frame->sequence, frame->width, frame->height, frame->frame_format, frame->step);
    }
    uvc_stream_stop(stream); uvc_stream_close(stream); return result;
}
int main(int argc, char **argv) {
    if (argc == 2 && !strcmp(argv[1], "--help")) {
        printf("Usage: %s [--capture uyvy|yuyv|mjpeg WIDTH HEIGHT FPS COUNT EXISTING_DIRECTORY]\n", argv[0]);
        puts("Enumerates USB 0bda:5840. Capture uses standard UVC negotiation, saves libuvc assembled frame buffers, not USB packets or guaranteed sensor-native data. Existing files are not overwritten."); return 0;
    }
    if (argc != 1 && !(argc == 8 && !strcmp(argv[1], "--capture"))) { fprintf(stderr, "Use --help for usage.\n"); return 2; }
    libusb_context *usb = NULL; int rc = libusb_init(&usb);
    if (rc < 0) { fprintf(stderr, "libusb init: %s\n", libusb_error_name(rc)); return 1; }
    libusb_device **list = NULL; ssize_t n = libusb_get_device_list(usb, &list);
    if (n < 0) { fprintf(stderr, "USB enumeration: %s\n", libusb_error_name((int)n)); libusb_exit(usb); return 1; }
    int matches = 0;
    for (ssize_t i = 0; i < n; ++i) {
        struct libusb_device_descriptor d;
        rc = libusb_get_device_descriptor(list[i], &d);
        if (rc < 0) { fprintf(stderr, "device descriptor unavailable: %s\n", libusb_error_name(rc)); continue; }
        if (d.idVendor == VID && d.idProduct == PID) { ++matches; usb_device(list[i], &d); }
    }
    libusb_free_device_list(list, 1);
    if (!matches) { fprintf(stderr, "No matching USB device found.\n"); libusb_exit(usb); return 1; }
    if (argc > 1 && matches != 1) { fprintf(stderr, "Capture requires exactly one matching USB device; found %d.\n", matches); libusb_exit(usb); return 1; }
    /* A libuvc-owned context supplies the event loop needed for streaming. */
    uvc_context_t *ctx = NULL; uvc_error_t urc = uvc_init(&ctx, NULL);
    if (urc < 0) { fprintf(stderr, "libuvc init: %s\n", uvc_strerror(urc)); libusb_exit(usb); return 1; }
    uvc_device_t **devices = NULL; urc = uvc_find_devices(ctx, &devices, VID, PID, NULL);
    int result = 0, opened = 0;
    if (urc < 0) { fprintf(stderr, "libuvc enumeration: %s\n", uvc_strerror(urc)); result = 1; }
    else {
        for (size_t i = 0; devices[i]; ++i) {
            uvc_device_handle_t *h = NULL;
            printf("UVC bus=%u address=%u\n", uvc_get_bus_number(devices[i]), uvc_get_device_address(devices[i]));
            urc = uvc_open(devices[i], &h);
            if (urc < 0) { fprintf(stderr, "  libuvc open: %s\n", uvc_strerror(urc)); result = 1; continue; }
            ++opened; uvc_details(h);
            if (argc > 1) result |= capture(h, &argv[2]);
            uvc_close(h);
        }
        uvc_free_device_list(devices, 1);
    }
    if (!opened) { fprintf(stderr, "No matching device opened through libuvc; USB descriptors above may still be useful.\n"); result = 1; }
    uvc_exit(ctx); libusb_exit(usb); return result;
}
