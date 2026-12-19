extends RefCounted
## Visual contacts for the isolated gym. Segment samples follow the animated skeleton.
const SEGMENTS := [
	["Spine01","Spine",.196], ["Spine02","Spine01",.174], ["Hips","Spine02",.155],
	["LeftArm","LeftForeArm",.105],["RightArm","RightForeArm",.105],
	["LeftForeArm","LeftHand",.073],["RightForeArm","RightHand",.073],
	["LeftUpLeg","LeftLeg",.094],["RightUpLeg","RightLeg",.094],
	["LeftLeg","LeftFoot",.077],["RightLeg","RightFoot",.077],["Head","Head",.106]
]
var sk: Skeleton3D
var anchors := {}
var parts := []
func bind(skeleton: Skeleton3D) -> void:
	sk=skeleton
	for seg in SEGMENTS:
		var a:=sk.find_bone(seg[0])
		var b:=sk.find_bone(seg[1])
		if a<0 or b<0: continue
		var node:=BoneAttachment3D.new()
		node.bone_name=seg[0]
		sk.add_child(node)
		anchors[seg[0]]=node
		parts.append([seg[0],a,b,seg[2]])

func point(id: int) -> Vector3:
	return sk.to_global(sk.get_bone_global_pose(id).origin)

func trace(start: Vector3,end: Vector3) -> Dictionary:
	var best := INF
	var hit := {}
	var line:=end-start
	if line.length_squared()<.0000001:return hit
	var forward:=line.normalized()
	for seg in parts:
		var x:=point(seg[1])
		var y:=point(seg[2])
		var rad: float=seg[3]
		if seg[0]=="Head":
			x+=Vector3.UP*.079
			y=x+Vector3.UP*.07
		# Short overlapping samples are robust even on frames with large dt.
		for k in range(5):
			var c:=x.lerp(y,float(k)/4.0)
			var v:=c-start
			var along:=v.dot(forward)
			var disc:=rad*rad-v.length_squared()+along*along
			if disc<0: continue
			var d:=along-sqrt(disc)
			if d < -.004 or d>line.length() or d>=best: continue
			best=d
			hit={"pos":start+forward*d,"part":seg[0]}
	return hit

func mount(part: String, pos: Vector3, direction: Vector3, mesh: Node3D) -> void:
	var anchor: BoneAttachment3D=anchors[part]
	anchor.add_child(mesh)
	var up:=Vector3.UP if absf(direction.y)<.97 else Vector3.RIGHT
	var pose:=Transform3D(Basis.looking_at(direction,up,true),pos-direction*.354)
	var basis_now:=sk.global_transform*sk.get_bone_global_pose(anchor.bone_idx)
	mesh.transform=basis_now.affine_inverse()*pose
	mesh.set_meta("part",part)

