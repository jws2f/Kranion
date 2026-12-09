import com.ericbarnhill.niftijio.NiftiVolume;
import java.io.File;
import javax.swing.JFileChooser;
import org.fusfoundation.kranion.model.image.ImageVolume;
import org.fusfoundation.kranion.model.image.ImageVolume4D;
import org.lwjgl.util.vector.*;

JFileChooser chooser = new JFileChooser();
chooser.setDialogTitle("Choose FIB file");
chooser.setFileSelectionMode(JFileChooser.FILES_ONLY);
chooser.setMultiSelectionEnabled(false);

// display a file chooser dialog to pick the .nii file
if (chooser.showOpenDialog(null) == JFileChooser.APPROVE_OPTION) {
    File file = chooser.getSelectedFile();
    
    NiftiVolume vol = NiftiVolume.read(file.getAbsolutePath());
    System.out.println(vol.header.magic.toString());
    
    for (int i=0; i<vol.header.dim[0]; i++) {
        System.out.println(i + ") " + vol.header.dim[i+1] + " (" + vol.header.pixdim[i+1] + " " + vol.header.decodeUnits(vol.header.xyz_unit_code)+ ")");
    }
    System.out.println(vol.header.info());
    
// find the min/max of the voxel values for scaling below
    double minVal = Double.MAX_VALUE;
    double maxVal = Double.MIN_VALUE;
    for (int x=0; x<vol.header.dim[1]; x++) {
        for (int y=0; y<vol.header.dim[2]; y++) {
            for (int z=0; z<vol.header.dim[3]; z++) {
                double val = vol.data.get(x, y, z, 0);
                if (val > maxVal) {
                    maxVal = val;
                }
                if (val < minVal) {
                    minVal = val;
                }
            }
        }
    }
    
    System.out.println("Max = " + maxVal + ", Min = " + minVal);
    
// create a volume to store the pressure/temperature .nii data, must match the source CT volume
    ImageVolume4D newImage = model.createImageVolume(ImageVolume.USHORT_VOXEL, vol.header.dim[1], vol.header.dim[2], vol.header.dim[3], 1);

    newImage.getDimension(0).setSampleSpacing(vol.header.pixdim[1]);
    newImage.getDimension(1).setSampleSpacing(vol.header.pixdim[2]);
    newImage.getDimension(2).setSampleSpacing(vol.header.pixdim[3]);
    
    newImage.getDimension(0).setSampleWidth(vol.header.pixdim[1]);
    newImage.getDimension(1).setSampleWidth(vol.header.pixdim[2]);
    newImage.getDimension(2).setSampleWidth(vol.header.pixdim[3]);
    
    // get ct volume and copy orientation
    ImageVolume ct = model.getCtImage();
    
    newImage.setAttribute("RescaleSlope", 1f);
    newImage.setAttribute("RescaleIntercept", 0f);
    newImage.setAttribute("ImageOrientationQ", (Quaternion)ct.getAttribute("ImageOrientationQ"));
    newImage.setAttribute("ImageTranslation", (Vector3f)ct.getAttribute("ImageTranslation"));
    
// This attribute will get displayed in the MR volumes list in the UI
    newImage.setAttribute("ProtocolName", "HAS Temperature Import");
    
// scale and copy the data to the new unsigned short data
    int sliceSize = (vol.header.dim[1]*vol.header.dim[2]);
    short[] destData = (short[])newImage.getData();
    
    for (int x=0; x<vol.header.dim[1]; x++) {
        for (int y=0; y<vol.header.dim[2]; y++) {
            for (int z=0; z<vol.header.dim[3]; z++) {
                double srcval = vol.data.get(x, y, z, 0);
                int voxOffset = x + y*(vol.header.dim[1]) + z*sliceSize;
                destData[voxOffset] = (short)(1024.0 * srcval/(maxVal - minVal)) + 1024;
            }
        }
    }
    
// set the new volume in the MR volumes list
    model.setMrImage(0, newImage);
    
}