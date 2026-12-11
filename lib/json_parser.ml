module T = Types
module R = ROMol

let fail field = invalid_arg ("Json_parser: missing or invalid " ^ field)

let member name = function
  | `Assoc fields -> List.assoc_opt name fields |> Option.value ~default:`Null
  | _ -> `Null

let members names json =
  List.find_map
    (fun name ->
      match member name json with
      | `Null -> None
      | value -> Some value)
    names

let list_member ?(default = []) name json =
  match member name json with
  | `List values -> values
  | `Null -> default
  | _ -> fail name

let int_of_json field = function
  | `Int value -> value
  | `Float value when Float.equal value (floor value) -> int_of_float value
  | `String value -> (
      match int_of_string_opt value with
      | Some value -> value
      | None -> fail field)
  | _ -> fail field

let float_of_json field = function
  | `Float value -> value
  | `Int value -> float_of_int value
  | `String value -> (
      match float_of_string_opt value with
      | Some value -> value
      | None -> fail field)
  | _ -> fail field

let int_member ?default names json =
  match members names json with
  | Some value -> int_of_json (String.concat "/" names) value
  | None -> (
      match default with
      | Some value -> value
      | None -> fail (String.concat "/" names))

let int_list_member ?(default = []) name json =
  match member name json with
  | `List values -> List.map (int_of_json name) values
  | `Null -> default
  | _ -> fail name

let bool_member ?(default = false) names json =
  match members names json with
  | Some (`Bool value) -> value
  | Some _ -> fail (String.concat "/" names)
  | None -> default

let string_member_opt names json =
  match members names json with
  | Some (`String value) -> Some value
  | Some _ -> fail (String.concat "/" names)
  | None -> None

let first_molecule json =
  match member "molecules" json with
  | `List (mol :: _) -> mol
  | `List [] -> fail "molecules"
  | `Null -> json
  | _ -> fail "molecules"

let first_representation mol_json =
  match list_member ~default:[] "representations" mol_json with
  | representation :: _ -> representation
  | [] -> `Assoc []

let aromatic_atom_indices mol_json =
  first_representation mol_json |> int_list_member ~default:[] "aromaticAtoms"

let aromatic_bond_indices mol_json =
  first_representation mol_json |> int_list_member ~default:[] "aromaticBonds"

let bond_atom_indices bond_json =
  match member "atoms" bond_json with
  | `List [ a1; a2 ] -> (int_of_json "atoms[0]" a1, int_of_json "atoms[1]" a2)
  | `Null ->
      ( int_member [ "a1"; "beginAtomIdx" ] bond_json,
        int_member [ "a2"; "endAtomIdx" ] bond_json )
  | _ -> fail "bond atoms"

let bond_order bond_json =
  int_member ~default:1 [ "bo"; "order" ] bond_json

let type_bond_type ~aromatic bond_json =
  if aromatic then T.Aromatic
  else
    match string_member_opt [ "bond_type"; "bondType" ] bond_json with
    | Some "SINGLE" | Some "Single" -> T.Single
    | Some "DOUBLE" | Some "Double" -> T.Double
    | Some "TRIPLE" | Some "Triple" -> T.Triple
    | Some "AROMATIC" | Some "Aromatic" -> T.Aromatic
    | Some _ -> fail "bond_type"
    | None -> (
        match bond_order bond_json with
        | 1 -> T.Single
        | 2 -> T.Double
        | 3 -> T.Triple
        | _ -> T.Single)

let romol_hybridization atom_json =
  match string_member_opt [ "hybridization"; "hyb" ] atom_json with
  | Some "SP" | Some "S" -> R.SP
  | Some "SP2" -> R.SP2
  | Some "SP3" -> R.SP3
  | Some _ -> fail "hybridization"
  | None -> R.SP3

let romol_atom ~aromatic_indices index atom_json =
  let isotope =
    match members [ "isotope"; "isotopeAtom" ] atom_json with
    | Some value -> Some (int_of_json "isotope" value)
    | None -> None
  in
  {
    R.atomic_number = int_member [ "Z"; "atomic_num"; "atomic_number" ] atom_json;
    formal_charge = int_member ~default:0 [ "chg"; "formal_charge" ] atom_json;
    isotope;
    hybridization = romol_hybridization atom_json;
    aromaticity =
      (if List.mem index aromatic_indices
       || bool_member ~default:false [ "aromatic" ] atom_json
      then R.Aromatic
      else R.NonAromatic);
    index;
  }

let atoms_and_bonds mol_json =
  (list_member "atoms" mol_json, list_member ~default:[] "bonds" mol_json)

let parse_conformer conformer_json =
  let coords =
    list_member "coords" conformer_json
    |> List.map (function
         | `List [ x; y; z ] ->
             ( float_of_json "coords[0]" x,
               float_of_json "coords[1]" y,
               float_of_json "coords[2]" z )
         | _ -> fail "coords")
    |> Array.of_list
  in
  { T.coords }

let parse_rdkit_molecule_graph_json (mol_json : Yojson.Basic.t) :
    R.MoleculeGraph.t =
  let atoms_json, bonds_json = atoms_and_bonds mol_json in
  let aromatic_indices = aromatic_atom_indices mol_json in
  let atoms =
    atoms_json
    |> List.mapi (fun idx atom_json ->
         let atom_with_defaults =
           match atom_json with
           | `Assoc fields when List.length fields = 0 || 
                               (not (List.exists (fun (name, _) -> 
                                  List.mem name ["Z"; "atomic_num"; "atomic_number"]) fields)) ->
               (* Apply defaults for missing atomic number *)
               `Assoc (("Z", `Int 6) :: fields)
           | _ -> atom_json
         in
         romol_atom ~aromatic_indices idx atom_with_defaults)
    |> Array.of_list
  in
  let graph = R.MoleculeGraph.create () in
  Array.iter (R.MoleculeGraph.add_vertex graph) atoms;
  List.iter
    (fun bond_json ->
      let a1, a2 = bond_atom_indices bond_json in
      if a1 < 0 || a1 >= Array.length atoms || a2 < 0 || a2 >= Array.length atoms
      then fail "bond atom index";
      R.MoleculeGraph.add_edge graph atoms.(a1) atoms.(a2))
    bonds_json;
  graph

let parse_rdkit_json_graph (json : Yojson.Basic.t) : R.MoleculeGraph.t =
  json |> first_molecule |> parse_rdkit_molecule_graph_json

let parse_rdkit_json_graph_string json =
  Yojson.Basic.from_string json |> parse_rdkit_json_graph

let parse_rdkit_mol_json (json : Yojson.Basic.t) : T.mol =
  let mol_json = first_molecule json in
  let atoms_json, bonds_json = atoms_and_bonds mol_json in
  let aromatic_atom_indices = aromatic_atom_indices mol_json in
  let aromatic_bond_indices = aromatic_bond_indices mol_json in
  let atoms =
    atoms_json
    |> List.mapi (fun id atom_json ->
           let atom_with_defaults =
             match atom_json with
             | `Assoc fields when List.length fields = 0 || 
                                 (not (List.exists (fun (name, _) -> 
                                    List.mem name ["Z"; "atomic_num"; "atomic_number"]) fields)) ->
                 (* Apply defaults for missing atomic number *)
                 `Assoc (("Z", `Int 6) :: fields)
             | _ -> atom_json
           in
           {
             T.id = id;
             atomic_num =
               int_member [ "Z"; "atomic_num"; "atomic_number" ] atom_with_defaults;
             formal_charge =
               int_member ~default:0 [ "chg"; "formal_charge" ] atom_with_defaults;
             aromatic =
               List.mem id aromatic_atom_indices
               || bool_member ~default:false [ "aromatic" ] atom_with_defaults;
             hydrogens = int_member ~default:0 [ "impHs"; "num_hydrogens" ] atom_with_defaults;
           })
    |> Array.of_list
  in
  let bonds =
    bonds_json
    |> List.mapi (fun id bond_json ->
           let a1, a2 = bond_atom_indices bond_json in
           {
             T.id = id;
             a1;
             a2;
             bond_type =
               type_bond_type ~aromatic:(List.mem id aromatic_bond_indices) bond_json;
           })
    |> Array.of_list
  in
  let adj = Array.make (Array.length atoms) [] in
  Array.iter
    (fun bond ->
      adj.(bond.T.a1) <- bond.a2 :: adj.(bond.a1);
      adj.(bond.a2) <- bond.a1 :: adj.(bond.a2))
    bonds;
  let conformers =
    list_member ~default:[] "conformers" mol_json |> List.map parse_conformer
  in
  { T.atoms = atoms; bonds; adj; conformers }
