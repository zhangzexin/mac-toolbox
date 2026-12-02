package local.zexin.toolbox;
public final class ScreenPower {
    public static void main(String[] args) throws Exception {
        if (args.length != 1 || (!args[0].equals("on") && !args[0].equals("off") && !args[0].equals("activity"))) System.exit(1);
        Class.forName("android.os.Looper").getMethod("prepareMainLooper").invoke(null);
        Class.forName("com.genymobile.scrcpy.Workarounds").getMethod("apply").invoke(null);
        Class<?> device = Class.forName("com.genymobile.scrcpy.device.Device");
        device.getMethod("keepActive", int.class).invoke(null, 0);
        if (args[0].equals("activity")) return;
        boolean on = args[0].equals("on");
        if (!((Boolean) device.getMethod("isScreenOn", int.class).invoke(null, 0))) {
            device.getMethod("pressReleaseKeycode", int.class, int.class, int.class).invoke(null, 224, 0, 0);
            Thread.sleep(500);
        }
        boolean ok = (Boolean) device.getMethod("setDisplayPower", int.class, boolean.class).invoke(null, 0, on);
        if (!ok) System.exit(1);
        System.out.println("OK");
    }
}
