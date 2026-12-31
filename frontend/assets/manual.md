# CeraFlaw Manual

CeraFlaw is an AI visual inspection system for ceramic tiles. A camera watches tiles pass a counting line, and every edge chip, surface defect and line/crack that crosses it is counted for the current batch.

## Before you start

1. Open CeraFlaw on the inspection computer. It starts its own inspection service, called the backend. The first start after installing can take a minute.
2. The home screen shows **Backend connected** in green when everything is ready. If it shows **Backend offline**, tap it to see what is wrong and try again.
3. On a phone or tablet, enter the inspection computer's address in **Settings** first.

## Camera setup

Follow these steps to ensure proper camera setup for the application:

1. **Connect the Camera:**  

   Make sure the camera is securely connected to your device.  

   Ensure the camera is connected to the application using the default settings.  

   If an external camera is being used, ensure it is correctly connected to your device.

2. **Check Camera Functionality:**  

   Verify that the camera is working properly. Open the camera application on your device and check for any errors or malfunctions.  

   If the camera is not functioning correctly, please contact product support services for assistance.

3. **Ensure High Megapixel Condition:**  

   Confirm that the camera is set to capture images in high megapixel condition. This ensures optimal image quality for the application's purposes.

4. **Contact Support:**  

   If you encounter any issues with the camera setup or functionality, please reach out to Product's support team for assistance.

5. **Troubleshooting:**  

   If you need further assistance troubleshooting camera issues, refer to the troubleshooting guide provided by the product support team.

6. **Additional Notes:**  

   - Make sure the camera lens is clean and free from any obstructions to avoid blurry or distorted images.

   - Check the camera settings to ensure they are configured according to the application's requirements.

   - Regularly update the camera drivers and software to ensure compatibility with the application.

### Recommended camera brands

1. Canon
2. Nikon

## Computer requirements

1. **Overheating**

   - **Desktop:**  

     Ensure that all fans are operational. Dust and debris can accumulate over time, obstructing airflow. Regularly clean the fans and vents to prevent overheating.

   - **Laptop:**  

     Check that the laptop's fans are functioning correctly. Laptops are more prone to overheating due to their compact size. Elevate the laptop to allow air circulation and avoid using it on soft surfaces that can block airflow.

     Connect the laptop charger directly to a wall outlet rather than relying solely on battery power during resource-intensive tasks to prevent overheating caused by power strain.

2. **GPU and CPU Requirements**

   - **Desktop:**  

     Ensure that your GPU meets the minimum requirements of an Nvidia RTX Card. A dedicated GPU with sufficient VRAM of 4GB is recommended for optimal performance.

     Similarly, verify that your CPU meets or exceeds the minimum processor requirements to run the application smoothly. A multi-core processor with a clock speed of at least 2.5 GHz is typically sufficient.

   - **Laptop:**  

     Due to their integrated graphics, laptops may have limitations compared to desktops. Ensure that your laptop's GPU meets the desktop requirements mentioned above for the CeraFlaw application.

     Check the CPU specifications to ensure it meets or exceeds the minimum requirements. A modern multi-core CPU with a base clock speed of at least 2.0 GHz is recommended for reliable performance.

## Running an inspection

**Photo spot-check:** open **Inspect**, enter the Batch ID and tile size, then choose **Take Photo**, **Upload Image** or **Try Sample Tile**. The result shows a large verdict and each defect found. Tap a defect for its confidence, severity, location and what to check.

**Line station:**

1. Open **Inspect** and choose **Live Line Station**.
2. Enter the **Batch ID** and **tile size**, then choose **Start Line Inspection**.
3. The screen shows the live camera view, the count for each defect type and the **live verdict** for the run so far.
4. If a red **This run will FAIL** warning appears, check the line straight away.
5. When the batch is done, choose **Finish Inspection**. The run is saved and its verdict is shown.

## Verdicts

| Verdict | Icon | Meaning |
|---|---|---|
| PASS | check | The tile meets spec. |
| REVIEW | warning triangle | A borderline defect. Check the tile by eye and confirm PASS or FAIL. |
| FAIL | cross | A defect over the limit. Pull the tile from the line. |
| INCOMPLETE | question mark | The run stopped early (camera, model or backend). Re-inspect the batch. |
| RUNNING | play | A line run that is still open. |

## Production History

Lists every saved inspection, newest first, with its verdict. Search by Batch ID, or filter by **Needs review**, **Fail**, **Incomplete**, **Line Station** or **Spot Check**. Tap a row to see its details.

**Resolving a REVIEW:** filter by **Needs review**, tap the inspection, then choose **Confirm PASS** or **Confirm FAIL**. Enter a reason and your name. The AI's original verdict is kept next to your decision. Each REVIEW can be resolved once.

Use **Export CSV** to copy the history or **Refresh** to reload. To remove one wrong record, open it and choose **Delete**: it goes to **Deleted items**, where it can be restored for 30 days.

**Demo records:** sample tiles, test videos and training runs should not count in your results. Open a record and choose **Mark as demo** to leave it out of the dashboard, batch views and exports, or **Mark as production** to count it again. Turn on **Show demo data** to see demo records in the list.

### Batches

Open a record and choose **Open batch** to see every record of that batch, its verdict counts and one overall result.

- **Merge into another batch** moves every record of this batch to the batch you enter, for example when the same pallet was typed as `b-001` and `B-001`.
- The pencil icon on a record moves just that record to the right batch.

Both ask for a reason and your name. The old batch ID is kept with the change, so nothing is lost.

| Column | Meaning |
|---|---|
| Edge Chipping | Chips or broken corners along tile edges |
| Surface Defects | Scratches and other marks on the tile surface |
| Line/Crack | Cracks running across or through the tile |

## Shift handoff

On the Dashboard, tap **Shift handoff** to see the last shift: inspections by verdict, defects, runs still running (choose **Take over** to continue one), open REVIEWs with how long they have waited, incomplete runs and notes.

The station also saves each shift's handoff when the shift ends, even if nobody opened it. Under **Saved at shift end**, tap a shift to see exactly what was handed over.

**Clock warning:** if the Dashboard says the station clock is ahead of or behind this device, set the station's date and time (or turn on automatic time). Shifts and handoffs use the station's clock.

## Verdict thresholds

Open **More > Verdict Thresholds** to change when a defect gives REVIEW or FAIL, whether any crack fails a tile, and how many counted defects fail a line run. Choose **Save** to apply the changes to new inspections, or **Reset to defaults** to go back to the server's values. Thresholds can't be changed while a line run is open.

## Backups

The station copies its inspection history and spot-check photos every night. Open
**More > Backups** to see when the next backup runs, the backups kept (30 days by
default) and whether the last one failed. A red message means history is not protected:
tell your administrator.

- **Back up now** makes a copy straight away, for example before an update.
- **Verify** checks that a backup is complete and undamaged.

Restoring a backup replaces all history, so it is not done from the app. Your
administrator stops the CeraFlaw backend on the station and runs the restore there.

## Notes

Enter a title and message and choose **Add** to keep a note, for example about a shift or a line issue. Notes are stored on this computer. Use the bin icon on a note to remove it.

## Settings

- **Dark mode** switches the whole app between light and dark themes.
- **Backend address** is where the app finds the CeraFlaw backend. Leave the default, `http://127.0.0.1:5000`, to use the one built into the desktop app.
