// SPDX-License-Identifier: GPL-2.0-only
/*
 * dell5323_buttons.c - Dedicated physical button ACPI driver for Dell Inspiron 13z 5323
 *
 * Hardware findings from Dell Inspiron 13z 5323 (BIOS A18) DSDT (DELL__ / IVB-CPT):
 *   - \_SB.PCI0.LPCB.MBT1 : _HID = PNP0C32, _UID = 1, GHID() -> Buffer { 0x01 }
 *       Triggered by EC _Q70: Notify(MBT1, 0x80) + Notify(AMW0, 0xD0) [0xE0F0 / 0x0001]
 *   - \_SB.PCI0.LPCB.MBT_ : _HID = PNP0C32,          GHID() -> Buffer { 0x02 }
 *       Triggered by EC _QAF: Notify(MBT_, 0x80) + Notify(AMW0, 0xD0) [0xE0F0 / 0x0002]
 *
 * This standalone module is strictly DMI-gated to "Dell Inc." / "Inspiron 5323"
 * and binds cleanly to ACPI PNP0C32 without modifying or conflicting with dell-wmi.
 */

#define pr_fmt(fmt) KBUILD_MODNAME ": " fmt

#include <linux/acpi.h>
#include <linux/dmi.h>
#include <linux/init.h>
#include <linux/input.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/slab.h>
#include <linux/version.h>

#define DRIVER_NAME "dell5323_buttons"

static unsigned int key_mbt1 = KEY_PROG1;
module_param(key_mbt1, uint, 0644);
MODULE_PARM_DESC(key_mbt1, "Linux input keycode for MBT1 (PNP0C32 GHID=1, default KEY_PROG1=148)");

static unsigned int key_mbt2 = KEY_PROG2;
module_param(key_mbt2, uint, 0644);
MODULE_PARM_DESC(key_mbt2, "Linux input keycode for MBT_ (PNP0C32 GHID=2, default KEY_PROG2=149)");

static bool force_load;
module_param(force_load, bool, 0444);
MODULE_PARM_DESC(force_load, "Bypass Dell Inspiron 5323 DMI check (for testing only)");

struct dell5323_btn_dev {
	struct acpi_device *adev;
	struct input_dev *input;
	u8 ghid;
};

static const struct dmi_system_id dell5323_dmi_table[] = {
	{
		.ident = "Dell Inspiron 13z 5323",
		.matches = {
			DMI_MATCH(DMI_SYS_VENDOR, "Dell Inc."),
			DMI_MATCH(DMI_PRODUCT_NAME, "Inspiron 5323"),
		},
	},
	{ }
};

static const struct acpi_device_id dell5323_btn_acpi_ids[] = {
	{ "PNP0C32", 0 },
	{ "", 0 },
};
MODULE_DEVICE_TABLE(acpi, dell5323_btn_acpi_ids);

static int dell5323_eval_ghid(struct acpi_device *adev, u8 *out_ghid)
{
	struct acpi_buffer buf = { ACPI_ALLOCATE_BUFFER, NULL };
	union acpi_object *obj;
	acpi_status status;
	int ret = 0;

	status = acpi_evaluate_object(adev->handle, "GHID", NULL, &buf);
	if (ACPI_FAILURE(status))
		return -ENODEV;

	obj = buf.pointer;
	if (!obj)
		return -EINVAL;

	if (obj->type == ACPI_TYPE_BUFFER && obj->buffer.length >= 1) {
		*out_ghid = obj->buffer.pointer[0];
	} else if (obj->type == ACPI_TYPE_INTEGER) {
		*out_ghid = (u8)obj->integer.value;
	} else {
		ret = -EINVAL;
	}

	kfree(buf.pointer);
	return ret;
}

static unsigned int dell5323_keycode_for_ghid(u8 ghid)
{
	switch (ghid) {
	case 1:
		return key_mbt1;
	case 2:
		return key_mbt2;
	default:
		return KEY_PROG3;
	}
}

static void dell5323_btn_notify(struct acpi_device *adev, u32 event)
{
	struct dell5323_btn_dev *bdev = acpi_driver_data(adev);
	unsigned int code;

	if (!bdev || !bdev->input)
		return;

	pr_info("ACPI notify on %s (GHID=0x%02x): event=0x%02x\n",
		acpi_device_bid(adev), bdev->ghid, event);

	if (event == 0x80) {
		code = dell5323_keycode_for_ghid(bdev->ghid);
		input_report_key(bdev->input, code, 1);
		input_sync(bdev->input);
		input_report_key(bdev->input, code, 0);
		input_sync(bdev->input);
	}
}

static int dell5323_btn_add(struct acpi_device *adev)
{
	struct dell5323_btn_dev *bdev;
	struct input_dev *input;
	u8 ghid = 0;
	int err;

	err = dell5323_eval_ghid(adev, &ghid);
	if (err) {
		pr_warn("GHID evaluation failed on %s (%d), defaulting to 0\n",
			acpi_device_bid(adev), err);
		ghid = 0;
	}

	bdev = kzalloc(sizeof(*bdev), GFP_KERNEL);
	if (!bdev)
		return -ENOMEM;

	input = input_allocate_device();
	if (!input) {
		kfree(bdev);
		return -ENOMEM;
	}

	input->name = "Dell Inspiron 13z 5323 Dedicated Buttons";
	input->phys = DRIVER_NAME "/input0";
	input->id.bustype = BUS_HOST;
	input->dev.parent = &adev->dev;

	__set_bit(EV_KEY, input->evbit);
	__set_bit(key_mbt1, input->keybit);
	__set_bit(key_mbt2, input->keybit);
	__set_bit(KEY_PROG1, input->keybit);
	__set_bit(KEY_PROG2, input->keybit);
	__set_bit(KEY_PROG3, input->keybit);
	__set_bit(KEY_PROG4, input->keybit);
	__set_bit(KEY_MICMUTE, input->keybit);

	err = input_register_device(input);
	if (err) {
		input_free_device(input);
		kfree(bdev);
		return err;
	}

	bdev->adev = adev;
	bdev->input = input;
	bdev->ghid = ghid;
	adev->driver_data = bdev;

	pr_info("Registered PNP0C32 button %s (GHID=0x%02x -> keycode %u)\n",
		acpi_device_bid(adev), ghid, dell5323_keycode_for_ghid(ghid));

	return 0;
}

#if LINUX_VERSION_CODE >= KERNEL_VERSION(6, 2, 0)
static void dell5323_btn_remove(struct acpi_device *adev)
{
	struct dell5323_btn_dev *bdev = acpi_driver_data(adev);

	if (bdev) {
		input_unregister_device(bdev->input);
		kfree(bdev);
	}
}
#else
static int dell5323_btn_remove(struct acpi_device *adev)
{
	struct dell5323_btn_dev *bdev = acpi_driver_data(adev);

	if (bdev) {
		input_unregister_device(bdev->input);
		kfree(bdev);
	}
	return 0;
}
#endif

static struct acpi_driver dell5323_btn_driver = {
	.name = DRIVER_NAME,
	.class = "hotkey",
	.ids = dell5323_btn_acpi_ids,
	.ops = {
		.add = dell5323_btn_add,
		.remove = dell5323_btn_remove,
		.notify = dell5323_btn_notify,
	},
};

static int __init dell5323_btn_init(void)
{
	if (!force_load && !dmi_check_system(dell5323_dmi_table)) {
		pr_info("Not a Dell Inspiron 13z 5323; skipping driver load.\n");
		return -ENODEV;
	}

	return acpi_bus_register_driver(&dell5323_btn_driver);
}

static void __exit dell5323_btn_exit(void)
{
	acpi_bus_unregister_driver(&dell5323_btn_driver);
}

module_init(dell5323_btn_init);
module_exit(dell5323_btn_exit);

MODULE_AUTHOR("Dell Inspiron 13z 5323 Linux Hardware Restoration Project");
MODULE_DESCRIPTION("ACPI PNP0C32 dedicated button driver for Dell Inspiron 13z 5323");
MODULE_LICENSE("GPL");
MODULE_VERSION("0.1.0");
