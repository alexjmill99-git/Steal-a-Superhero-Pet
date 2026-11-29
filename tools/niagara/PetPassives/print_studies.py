"""Animate eight licensed-in-project shop illustrations while their physical rigs are pending.
Coordinates are percentages of each 4:5 source. Warp fields stay local to the limb;
the same field displaces the detached prints' source points in each exported pose.
Run with uv run --with pillow --with numpy --with opencv-python-headless.
"""
from pathlib import Path
import hashlib
import json
import math
import cv2
import numpy as np
from PIL import Image, ImageDraw
HERE=Path(__file__).resolve().parent
REPO=HERE.parents[2]
OUT=REPO/"world/art/PetPassives"
PRINTS=REPO/"storefront/paid-pets"

# Outer silhouette, optional detached silhouette, idle/travel attachment points,
# then local deformation handles (centre, radius, x/y excursion, phase).
STUDIES={
"E01": ("0,48 8,34 9,24 22,21 34,23 39,33 47,28 64,31 69,38 71,49 82,58 91,84 84,88 75,84 68,63 62,58 65,72 62,85 43,81 43,73 50,59 41,53 37,69 31,69 29,52 23,52 14,70 8,73 12,58 16,43 6,52 / 61,22 65,12 72,9 75,5 81,12 92,12 97,17 98,24 91,32 80,34 67,29",[(59,33)],[(53,79),(87,83)],[(53,76,22,5,-3,0),(86,77,19,-5,3,0),(80,20,18,0,2,0)]),
"E02": ("0,53 8,48 15,48 23,51 24,43 18,42 17,37 22,27 29,20 41,17 54,17 62,19 65,25 70,33 73,35 77,25 71,25 66,18 65,15 84,8 95,7 98,16 92,21 88,22 90,27 81,49 78,54 85,73 86,82 92,91 89,95 73,96 67,88 62,95 45,96 42,92 33,94 20,90 11,80 4,68",[(12,61)],[(8,66)],[(13,65,23,-4,-6,0),(76,88,17,4,-2,0),(42,88,20,-4,2,0)]),
"E03": ("1,53 5,44 12,40 14,43 10,49 15,54 26,54 19,48 18,44 22,42 26,43 32,36 42,32 58,28 64,27 66,30 65,34 67,35 71,31 69,27 71,25 76,28 79,26 80,29 85,30 81,35 75,40 71,48 62,53 59,62 69,68 75,69 77,74 61,75 56,70 49,73 57,77 58,84 45,87 32,85 32,79 30,73 23,73 18,80 2,80 1,76 5,63",[(40,47),(60,43)],[(10,46)],[(10,49,18,-4,-6,0),(40,78,18,5,-3,0),(67,70,14,-4,2,0)]),
"E04": ("0,74 8,58 14,50 17,47 12,44 12,36 18,28 27,29 32,35 32,26 36,16 44,11 55,11 59,18 76,19 81,20 84,17 89,19 90,29 87,36 84,40 81,47 72,51 66,58 67,65 73,67 76,72 83,72 94,90 87,94 61,94 53,90 48,81 44,75 42,82 33,84 23,81 22,75 15,82 3,83",[(53,67)],[(75,87)],[(70,82,22,5,-4,0),(32,76,17,-4,3,0)]),
"E05": ("0,0 12,8 22,17 20,7 23,4 28,20 38,26 44,18 45,12 50,9 65,7 75,10 76,14 84,18 85,21 79,25 73,25 83,31 83,39 75,33 73,42 67,37 62,47 58,45 54,54 63,57 67,55 69,57 71,63 68,60 63,61 65,65 70,66 69,77 65,80 66,73 62,70 60,76 55,84 57,72 52,68 47,78 43,80 43,75 48,66 44,62 40,61 39,65 36,63 29,75 24,83 25,71 16,83 18,65 5,67 14,54 2,59 12,46 0,50 / 63,38 74,31 86,32 100,25 96,30 100,31 100,36 91,41 98,41 85,49 78,52 71,51 65,56 58,54",[(32,36),(76,39)],[(8,25),(92,34)],[(14,29,33,1,-8,0),(87,38,28,-2,-6,0)]),
"E06": ("4,38 1,29 2,19 7,11 15,5 25,2 32,4 35,7 32,12 22,11 13,16 11,23 14,30 19,34 24,27 35,26 39,20 47,16 44,13 53,16 61,17 67,21 70,31 67,38 61,45 53,46 54,50 64,54 69,61 68,69 63,71 58,69 57,61 50,59 45,61 50,68 55,74 57,83 52,82 47,74 44,72 47,82 48,87 44,85 39,77 37,76 40,87 36,87 30,79 29,85 25,82 24,71 20,65 17,56 14,57 13,62 10,60 8,54 5,56 2,52 4,45 10,41",[(48,26),(31,48)],[(27,8)],[(22,15,25,7,-2,0),(30,70,24,-5,4,0)]),
"P01": ("0,12 6,7 15,4 24,5 32,10 38,18 39,26 33,34 39,39 33,42 24,40 16,41 17,37 7,34 2,28 / 29,45 35,40 32,31 31,20 34,8 38,4 44,7 51,12 64,11 72,14 86,9 93,8 95,12 93,23 90,29 91,37 87,42 81,45 89,48 96,58 98,65 96,75 90,79 78,80 72,75 68,68 59,65 57,70 52,73 43,75 35,76 28,71 22,67 12,72 2,77 4,65 1,59 13,53 6,51 0,51 13,45",[(18,24)],[(12,20)],[(17,24,24,4,5,0),(84,66,15,-3,2,0)]),
"P02": ("0,0 9,5 18,14 28,27 35,35 40,37 45,35 54,35 64,39 69,42 78,37 87,25 100,8 100,27 94,40 99,35 100,43 95,52 100,50 100,58 90,65 99,63 92,70 79,73 71,79 68,83 63,85 62,82 57,88 51,84 54,78 47,79 44,84 38,89 34,86 32,89 29,85 27,81 19,84 23,76 11,82 14,75 4,77 9,70 0,71 5,61 0,62 0,52 12,51 0,46 0,36 12,41 0,29",[(18,30),(86,38)],[(6,17),(95,25)],[(12,26,36,2,-8,0),(91,31,33,-1,-8,0)])
}

def render():
    OUT.mkdir(parents=True,exist_ok=True)
    pages={}
    animations={}
    for id,(outline,idle,wake,handles) in STUDIES.items():
        if id[0]=='E':
            src=Image.open(REPO/"storefront/paid-pets/CollectorEditions.png")
            i=int(id[1:])-1
            cw,ch=src.width//3,src.height//2
            x,y=i%3*cw,i//3*ch
            src=src.crop((x,y,x+cw,y+ch))
        else:
            src=Image.open(PRINTS/(("QuasarRedPanda" if id=="P01" else "SpearwingGyrfalcon")+".png"))
        src=src.convert("RGB").resize((256,320),Image.Resampling.LANCZOS)
        m=Image.new("L",src.size)
        for polygon in outline.split(" / "):
            corners=[tuple(float(v)*size/100 for v,size in zip(pair.split(","),src.size)) for pair in polygon.split()]
            ImageDraw.Draw(m).polygon(corners,fill=255)
        rgb=np.array(src)
        mask=np.array(m)
        kernel=np.ones((9,9),np.uint8)
        labels=np.where(mask>0,cv2.GC_PR_FGD,cv2.GC_PR_BGD).astype('uint8')
        labels[cv2.dilate(mask,kernel)==0]=cv2.GC_BGD
        labels[cv2.erode(mask,kernel)>0]=cv2.GC_FGD
        cv2.setRNGSeed(7)
        cv2.grabCut(rgb,labels,None,np.zeros((1,65),np.float64),np.zeros((1,65),np.float64),3,cv2.GC_INIT_WITH_MASK)
        alpha=(labels%2)*255
        rgba=np.dstack([rgb,alpha])
        h,w=alpha.shape
        yy,xx=np.mgrid[:h,:w].astype('float32')
        page=Image.new("RGBA",(1024,1024))
        poses=[]
        for n in range(16):
            phase=2*math.pi*n/16
            def field(x,y):
                dx,dy=0,0
                for cx,cy,r,u,v,lag in handles:
                    influence=np.exp(-2*((x-cx)**2+(y-cy)**2)/r**2)*math.sin(phase+lag)
                    dx+=influence*u
                    dy+=influence*v
                return dx,dy
            dx,dy=field(xx*100/w,yy*100/h)
            warped=cv2.remap(rgba,xx-dx*w/100,yy-dy*h/100,cv2.INTER_LINEAR,borderMode=cv2.BORDER_CONSTANT)
            im=Image.fromarray(warped).resize((192,240),Image.Resampling.LANCZOS)
            page.paste(im,(n%4*192,n//4*240))
            def move(pt):
                dx,dy=field(*pt)
                return [round((pt[0]+dx)/100,4),round((pt[1]+dy)/100,4)]
            poses.append({"idle":list(map(move,idle)),"wake":list(map(move,wake))})
        file="PetPrintStride_"+id+".png"
        page.save(OUT/file)
        pages[file]={"sha256":hashlib.sha256((OUT/file).read_bytes()).hexdigest(),"poses":poses,"species":id}
    (OUT/"print-poses.json").write_text(json.dumps({"pages":pages},separators=(",",":"))+"\n")
if __name__=="__main__":
    render()

