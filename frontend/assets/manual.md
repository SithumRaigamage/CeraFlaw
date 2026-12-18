# CeraFlaw Manual

CeraFlaw is an AI visual inspection system for ceramic tiles. A camera watches tiles pass a counting line, and every edge chip, surface defect and line/crack that crosses it is counted for the current batch.

## Before you start

1. Start the CeraFlaw backend on the inspection computer (`python -m ceraflaw` in the `backend` folder).
2. Open CeraFlaw. The home screen shows **Backend connected** in green when the app can reach it. If it shows **Backend offline**, check that the backend is running and that the address in **Settings** is correct.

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

1. Choose **Start** on the home screen.
2. Select the **tile size** being produced, and enter the **Batch ID** for this run.
3. Choose **Start inspection**. The detection screen opens.
4. The left side shows the live camera view, with detected defects boxed and the red counting line. The right side shows the running count for each defect type.
5. When the batch is done, choose **Finish and save**. Detection stops and the counts are saved to Production History.

## Production History

Lists every saved inspection, newest first: batch ID, tile size, start time, and the count of each defect type and the total. Use **Refresh** to reload, or the bin icon to clear all history.

| Column | Meaning |
|---|---|
| Edge Chipping | Chips or broken corners along tile edges |
| Surface Defects | Scratches and other marks on the tile surface |
| Line/Crack | Cracks running across or through the tile |

## Notes

Enter a title and message and choose **Add** to keep a note, for example about a shift or a line issue. Notes are stored on this computer. Use the bin icon on a note to remove it.

## Settings

- **Dark mode** switches the whole app between light and dark themes.
- **Backend address** is where the app finds the CeraFlaw backend. The default is `http://127.0.0.1:5000`.
