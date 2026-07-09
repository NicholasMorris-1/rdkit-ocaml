open Rdkit_ocaml
open Helper


let test_smiles = "c1ccc2c(c1)CCC2"

let test_json = get_json_from_smiles test_smiles

let pretty_print_json json_str =
  let json = Yojson.Safe.from_string json_str in
  Yojson.Safe.pretty_to_string json

let pretty_json = pretty_print_json test_json

let () = print_endline pretty_json
