# CMU Graphics Lab Motion Capture Database

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217.

[Source and use conditions](https://mocap.cs.cmu.edu/) · [Subject 16](https://mocap.cs.cmu.edu/search.php?subjectnumber=16) · [Capture format](https://mocap.cs.cmu.edu/info.php)

The following source files are used offline by `../motion.py`. Do not resell the data or converted motion files separately. Keep the acknowledgement in the game credits when shipping these clips.

- [16.asf](https://mocap.cs.cmu.edu/subjects/16/16.asf) contains the subject skeleton.
- [16_01.amc](https://mocap.cs.cmu.edu/subjects/16/16_01.amc) supplies the standing and jump samples.
- [16_15.amc](https://mocap.cs.cmu.edu/subjects/16/16_15.amc) supplies the walk.
- [16_35.amc](https://mocap.cs.cmu.edu/subjects/16/16_35.amc) supplies the jog.

The game uses the sampled leg and torso motion with retiming, rest-pose conversion, edited jump and foot contacts. The game-specific upper-body clips, sockets, and finger poses are authored separately.
