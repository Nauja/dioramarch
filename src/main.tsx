import { useEffect, useState } from 'react';
import { createRoot } from 'react-dom/client';
import 'bootstrap/dist/css/bootstrap.min.css';
import Button from 'react-bootstrap/Button';
import Form from 'react-bootstrap/Form';
import Dropdown from 'react-bootstrap/Dropdown';
import Modal from 'react-bootstrap/Modal';
import { startEngine } from './engine';
import './styles.scss';

const SPEED_CHOICES = [0.5, 1, 1.5, 2];
const VIEW_CHOICES = ['Beauty', 'March steps', 'Normals', 'Materials'];
const LOOK_CHOICES = [
  ['natural', 'Natural'], ['cinema', 'Cinema'], ['storybook', 'Storybook'],
  ['engraving', 'Engraving'], ['woodblock', 'Woodblock'], ['riso', 'Riso print'], ['pixel', 'Pixel art'],
];

const EXPORT_CHOICES = [
  ['low', 'Low', 'quick preview'], ['medium', 'Medium', 'most uses'], ['high', 'High', 'large file'],
];
const PRINT_CHOICES = [
  ['resin', 'Resin printer', 'STL'], ['filament', 'Filament printer', 'STL'], ['colour', 'Colour printer', 'FBX'],
];
const PRINT_WIDTHS = [100, 150, 200, 300];

function RangeControl({ id, label, min, max, step, className = '' }: { id: string; label: string; min: number; max: number; step: number; className?: string }) {
  return <Form.Range id={id} min={min} max={max} step={step} aria-label={label} className={className} />;
}

function App() {
  const [aboutOpen, setAboutOpen] = useState(false);
  useEffect(() => {
    startEngine();
  }, []);

  return <main className="app-shell">
    <section id="stage" className="stage" aria-label="Interactive diorama">
      <canvas id="view" tabIndex={0} aria-label="Miniature diorama. Drag or use the arrow keys to orbit, scroll to zoom, click an object to outline it." />
      <h1>Dioramarch</h1>
      <nav className="brand-links" aria-label="Project links">
        <Button type="button" variant="link" className="about-link" onClick={() => setAboutOpen(true)}>About</Button>
        <a className="repo-link" href="https://github.com/Nauja/dioramarch" target="_blank" rel="noreferrer">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path fill="currentColor" d="M12 .9a11.1 11.1 0 0 0-3.51 21.63c.56.1.76-.24.76-.54v-2.08c-3.1.67-3.76-1.32-3.76-1.32-.51-1.3-1.24-1.64-1.24-1.64-1.01-.69.08-.68.08-.68 1.12.08 1.7 1.15 1.7 1.15.99 1.69 2.6 1.2 3.23.91.1-.72.39-1.2.7-1.48-2.48-.28-5.09-1.24-5.09-5.53 0-1.22.44-2.22 1.15-3-.12-.28-.5-1.42.11-2.96 0 0 .94-.3 3.05 1.15a10.6 10.6 0 0 1 5.55 0c2.11-1.45 3.05-1.15 3.05-1.15.61 1.54.23 2.68.11 2.96.72.78 1.15 1.78 1.15 3 0 4.3-2.62 5.24-5.11 5.52.4.35.75 1.03.75 2.08v3.08c0 .3.2.65.77.54A11.1 11.1 0 0 0 12 .9Z" /></svg>
          <span>Nauja/dioramarch</span>
        </a>
      </nav>
      <Modal show={aboutOpen} onHide={() => setAboutOpen(false)} onEnter={() => dispatchEvent(new Event('padlabels'))} centered scrollable size="lg" contentClassName="about-modal" aria-labelledby="about-title">
        <Modal.Header closeButton>
          <Modal.Title id="about-title">About Dioramarch</Modal.Title>
        </Modal.Header>
        <Modal.Body>
          <p className="about-intro">Dioramarch is a collection of original, living tabletop worlds. Use the timeline to explore the first three years or move through the ages of a story. Seasons, day and night, and scene events follow along.</p>
          <section aria-labelledby="about-how">
            <h3 id="about-how">How it works</h3>
            <p>Instead of assembling each scene from fixed 3D models, every world is described by a time-aware signed distance field in GLSL. That single procedural description shapes its terrain, buildings, materials, weather, and motion.</p>
            <p>Raymarching turns that description into an image. For each pixel, a ray travels through the scene, using the distance field to find surfaces; the shader then calculates their material and lighting. WebGL runs this per-pixel work on the GPU. The CPU still handles the interface, camera input, and timeline, but it does not build and draw every scene object one by one.</p>
          </section>
          <section aria-labelledby="about-controls">
            <h3 id="about-controls">Controls</h3>
            <dl>
              <div><dt>Orbit</dt><dd>Drag, or arrow keys / Right stick</dd></div>
              <div><dt>Zoom</dt><dd>Scroll / <kbd data-pad="6">LT</kbd> <kbd data-pad="7">RT</kbd></dd></div>
              <div><dt>Outline an object</dt><dd>Click it / Point with the left stick, then <kbd data-pad="0">A</kbd></dd></div>
              <div><dt>Adjust the view</dt><dd>Player controls / D-pad up, down to change the look</dd></div>
              <div><dt>Photo mode</dt><dd><kbd>P</kbd>, or the camera button / <kbd data-pad="3">Y</kbd></dd></div>
            </dl>
          </section>
          <section aria-labelledby="about-export">
            <h3 id="about-export">Export and print</h3>
            <dl>
              <div><dt>3D software</dt><dd>The current moment as an FBX</dd></div>
              <div><dt>Resin or filament printer</dt><dd>A 100–300 mm print as STL</dd></div>
              <div><dt>Colour printer</dt><dd>A 100–300 mm print as FBX</dd></div>
            </dl>
            <p>Select scene objects first to export only that selection.</p>
          </section>
        </Modal.Body>
      </Modal>
      <div id="padPointer" className="pad-pointer" aria-hidden="true" hidden />
      <p id="stat" className="stats" />
      <p id="msg" className="status-message" role="status">Compiling the shader. The first load can take up to half a minute on some GPUs.</p>
    </section>
    <Form id="panel" className="control-panel">
      <div id="exportStatus" className="export-status" role="status" hidden>
        <div id="exportWork" className="export-work"><span id="exportText" /><progress id="exportBar" max={1} value={0} aria-label="Export progress" /></div>
        <span id="exportNote" />
        <Button type="button" id="exportCancel" variant="secondary">Cancel</Button>
      </div>
      <div id="picked" className="export-status" role="status" hidden>
        <span id="pickedText" />
        <Button type="button" id="pickedClear" variant="secondary">Clear</Button>
      </div>
      <div id="padHelp" className="pad-help" role="group" aria-label="Gamepad controls" hidden>
        <span>Right stick: orbit</span><span><kbd data-pad="6">LT</kbd><kbd data-pad="7">RT</kbd> zoom</span><span><kbd data-pad="4">LB</kbd><kbd data-pad="5">RB</kbd> back and forward in time</span><span><kbd data-pad="9">Menu</kbd> play or pause</span>
        <span>Left stick: pointer</span><span><kbd data-pad="0">A</kbd> select</span><span><kbd data-pad="2">X</kbd> add to the selection</span><span><kbd data-pad="1">B</kbd> clear it</span>
        <span>D-pad left, right: scene</span><span>D-pad up, down: look</span><span><kbd data-pad="11">right stick press</kbd> follow the story</span><span><kbd data-pad="3">Y</kbd> photo mode</span><span><kbd data-pad="8">View</kbd> show or hide this</span>
      </div>
      <div id="photo" className="photo-panel" role="group" aria-label="Photo mode" hidden>
        <p className="photo-help for-mouse">Drag to look, <kbd data-code="KeyW">W</kbd><kbd data-code="KeyA">A</kbd><kbd data-code="KeyS">S</kbd><kbd data-code="KeyD">D</kbd> to move, <kbd data-code="KeyQ">Q</kbd><kbd data-code="KeyE">E</kbd> down and up, <kbd>Shift</kbd> faster, <kbd>Alt</kbd> slower. Scroll to zoom. Click to focus.</p>
        <p className="photo-help for-touch">Drag to look, two fingers to move, pinch to go forward or back. Tap to focus.</p>
        <p className="photo-help for-pad">Left stick to move, right stick to look, <kbd data-pad="6">LT</kbd><kbd data-pad="7">RT</kbd> down and up, <kbd data-pad="10">left stick press</kbd> faster. D-pad: up and down to zoom, left and right to focus. <kbd data-pad="4">LB</kbd><kbd data-pad="5">RB</kbd> tilt, <kbd data-pad="11">right stick press</kbd> level. <kbd data-pad="2">X</kbd> autofocus, <kbd data-pad="3">Y</kbd> look, <kbd data-pad="9">Menu</kbd> time, <kbd data-pad="8">View</kbd> hide this, <kbd data-pad="1">B</kbd> exit, <kbd data-pad="0">A</kbd> take the photo.</p>
        <div className="photo-controls">
          <label>Lens <RangeControl id="photoLens" label="Lens" min={Math.log(14)} max={Math.log(200)} step={0.01} /><output id="photoLensValue" /></label>
          <label>Focus <RangeControl id="photoFocus" label="Focus distance" min={Math.log(0.05)} max={Math.log(12)} step={0.01} /><output id="photoFocusValue" /></label>
          <label>Blur <RangeControl id="photoBlur" label="Background blur" min={0} max={100} step={1} /><output id="photoBlurValue" /></label>
          <label>Tilt <RangeControl id="photoTilt" label="Tilt" min={-45} max={45} step={1} /><output id="photoTiltValue" /></label>
        </div>
        <div className="photo-actions">
          <Button type="button" id="photoAuto" variant="secondary" aria-pressed="true" title="Keep the middle of the picture in focus">Autofocus</Button>
          <Button type="button" id="photoPlay" variant="secondary">Run time</Button>
          <Form.Select id="photoLook" aria-label="Look" defaultValue="natural">{LOOK_CHOICES.map(([key, label]) => <option key={key} value={key}>{label}</option>)}</Form.Select>
          <Form.Select id="photoSize" aria-label="Photo size" defaultValue={2}><option value={1}>Screen size</option><option value={2}>2× size</option><option value={3}>3× size</option></Form.Select>
          <span id="photoNote" className="photo-note" role="status" />
          <Button type="button" id="photoExit" variant="secondary">Exit</Button>
          <Button type="button" id="photoTake" className="photo-take">Take photo</Button>
        </div>
      </div>
      <p id="tale" className="story-caption" aria-live="off" />
      <div className="timeline-panel">
      <div className="timeline-row">
        <div className="track timeline-track" id="timelineTrack">
          <RangeControl id="timeline" label="Scene timeline" min={0} max={1} step={0.001} />
          <div className="timeline-segments" id="timelineSegments" aria-hidden="true" />
          <div className="timeline-tooltip" id="timelineTooltip" role="tooltip" hidden />
        </div>
      </div>
      <div className="player-controls" aria-label="Timeline controls">
        <div className="player-left-controls">
        <Button type="button" id="play" className="player-button" aria-label="Pause" title="Pause">
          <svg id="playIcon" viewBox="0 0 24 24" aria-hidden="true"><path d="M8 5v14M16 5v14" /></svg>
        </Button>
        <Button type="button" id="seekBack" className="player-button seek-button" aria-label="Back one year" title="Back one year">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m11 5-8 7 8 7zM21 5l-8 7 8 7z" /></svg>
        </Button>
        <Button type="button" id="seekForward" className="player-button seek-button" aria-label="Forward one year" title="Forward one year">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="m3 5 8 7-8 7zM13 5l8 7-8 7z" /></svg>
        </Button>
        <Dropdown className="speed-dropdown" drop="up">
          <Dropdown.Toggle id="speedToggle" variant="secondary" aria-label="Playback speed">1x</Dropdown.Toggle>
          <Dropdown.Menu align="start" className="speed-menu" renderOnMount>
            <div className="speed-current"><span id="speedValue">1x</span></div>
            <RangeControl id="speed" label="Playback rate" min={0.25} max={10} step={0.05} />
            <div className="speed-options">
              {SPEED_CHOICES.map((rate) => <Dropdown.Item as="button" type="button" key={rate} data-speed={rate} aria-pressed={rate === 1}>{`${rate}x`}</Dropdown.Item>)}
            </div>
          </Dropdown.Menu>
        </Dropdown>
        <Dropdown className="scene-picker" drop="up">
          <Dropdown.Toggle id="sceneToggle" variant="secondary" aria-label="Choose a diorama scene">Village</Dropdown.Toggle>
          <Dropdown.Menu id="scenes" aria-label="Available scenes" renderOnMount />
        </Dropdown>
        <p id="when" className="when" />
        </div>
        <div className="player-right-controls">
        <Button type="button" id="sound" className="player-button sound-control" variant="secondary" aria-label="Enable sound" title="Enable sound" aria-pressed="false">
          <svg id="soundIcon" viewBox="0 0 24 24" aria-hidden="true"><path d="M11 5 6 9H3v6h3l5 4zM17 9l5 6m0-6-5 6" /></svg>
        </Button>
        <Button type="button" id="follow" className="player-button tracking-control" variant="secondary" aria-label="Follow story" title="Follow story" aria-pressed="true" hidden>
          <svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="8" /><circle cx="12" cy="12" r="3" /><path d="M12 1v3m0 16v3M1 12h3m16 0h3" /></svg>
        </Button>
        <Dropdown className="look-dropdown" drop="up">
          <Dropdown.Toggle id="lookToggle" className="look-toggle" variant="secondary" aria-label="Look: Natural" title="Look: Natural">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3a9 9 0 1 0 9 9c0-1.1-.9-2-2-2h-1.2a1.8 1.8 0 0 1-1.6-2.7A2 2 0 0 0 14.5 4H12Z" /><circle cx="7.5" cy="11" r="1" /><circle cx="10" cy="7.5" r="1" /><circle cx="14" cy="7" r="1" /></svg>
            <span id="lookValue">Natural</span>
          </Dropdown.Toggle>
          <Dropdown.Menu align="end" className="look-menu" renderOnMount>
            {LOOK_CHOICES.map(([key, label]) => <Dropdown.Item as="button" type="button" key={key} data-look-mode={key} aria-pressed={key === 'natural'}>{label}</Dropdown.Item>)}
          </Dropdown.Menu>
        </Dropdown>
        <Dropdown className="view-dropdown" drop="up">
          <Dropdown.Toggle id="viewToggle" className="view-toggle" variant="secondary" aria-label="View: Beauty" title="View: Beauty">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12Z" /><circle cx="12" cy="12" r="3" /></svg>
            <span id="viewValue">Beauty</span>
          </Dropdown.Toggle>
          <Dropdown.Menu align="end" className="view-menu" renderOnMount>
            {VIEW_CHOICES.map((label, mode) => <Dropdown.Item as="button" type="button" key={label} data-view-mode={mode} aria-pressed={mode === 0}>{label}</Dropdown.Item>)}
          </Dropdown.Menu>
        </Dropdown>
        <Dropdown className="quality-dropdown" drop="up">
          <Dropdown.Toggle id="qualityToggle" className="quality-toggle" variant="secondary" aria-label="Quality: Auto" title="Quality: Auto">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4.5 18a9 9 0 1 1 15 0zM12 13l4-4" /><circle cx="12" cy="13" r="1" /></svg>
            <span id="qualityValue">Auto</span>
          </Dropdown.Toggle>
          <Dropdown.Menu align="end" className="quality-menu" renderOnMount>
            <Dropdown.Item as="button" type="button" data-quality-mode="0" aria-pressed="true">Auto</Dropdown.Item>
            <Dropdown.Item as="button" type="button" data-quality-mode="0.4" aria-pressed="false">Low</Dropdown.Item>
            <Dropdown.Item as="button" type="button" data-quality-mode="0.65" aria-pressed="false">Medium</Dropdown.Item>
            <Dropdown.Item as="button" type="button" data-quality-mode="1" aria-pressed="false">Full</Dropdown.Item>
          </Dropdown.Menu>
        </Dropdown>
        <div className="effects-control">
          <Button id="fxOpen" className="effects-toggle" variant="secondary" aria-label="Effects" title="Effects" aria-expanded="false" aria-controls="fx">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 6h9m4 0h3M4 12h3m4 0h9M4 18h9m4 0h3" /><circle cx="15" cy="6" r="2" /><circle cx="9" cy="12" r="2" /><circle cx="15" cy="18" r="2" /></svg>
          </Button>
          <div id="fx" className="effects-panel" hidden>
            <Form.Check id="fx-on" label="Effects on" />
            <Form.Check id="fx-aa" label="Anti-aliasing" />
            <label className="effect-range">Bloom <RangeControl id="fx-bloom" label="Bloom" min={0} max={100} step={1} /></label>
            <label className="effect-range">Depth of field <RangeControl id="fx-dof" label="Depth of field" min={0} max={100} step={1} /></label>
            <label className="effect-range">Sharpness <RangeControl id="fx-sharp" label="Sharpness" min={0} max={100} step={1} /></label>
            <label className="effect-range">Vignette <RangeControl id="fx-vignette" label="Vignette" min={0} max={100} step={1} /></label>
            <Form.Check id="fx-sky" label="Fireworks, rainbows, shooting stars" />
            <Button id="fxReset" variant="outline-light">Reset effects</Button>
          </div>
        </div>
        <Button type="button" id="photoOpen" className="player-button" variant="secondary" aria-label="Photo mode" title="Photo mode (P)">
          <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M4 8h3l2-3h6l2 3h3v11H4z" /><circle cx="12" cy="13" r="3.5" /></svg>
        </Button>
        <Dropdown className="export-dropdown" drop="up">
          <Dropdown.Toggle id="exportToggle" className="export-toggle" variant="secondary" aria-label="Export this moment" title="Export this moment">
            <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 15V4m-4 4 4-4 4 4M5 14v5h14v-5" /></svg>
          </Dropdown.Toggle>
          <Dropdown.Menu align="end" className="export-menu" renderOnMount>
            <Dropdown.Header>For the screen, as FBX</Dropdown.Header>
            {EXPORT_CHOICES.map(([key, label, hint]) => <Dropdown.Item as="button" type="button" key={key} data-export={key}>{label}<small>{hint}</small></Dropdown.Item>)}
            <Dropdown.Header>For 3D printing</Dropdown.Header>
            <label className="export-width" htmlFor="printWidth" title="For a selection: its longest side">Width<Form.Select id="printWidth" size="sm" defaultValue={200}>{PRINT_WIDTHS.map(w => <option key={w} value={w}>{w} mm</option>)}</Form.Select></label>
            {PRINT_CHOICES.map(([key, label, hint]) => <Dropdown.Item as="button" type="button" key={key} data-export={key}>{label}<small>{hint}</small></Dropdown.Item>)}
            <p className="export-hint" id="exportWhat">Exports the whole scene. Select objects to export only those.</p>
            <p className="export-hint">Solid shapes only: no rain, falling snow, smoke or light effects.</p>
          </Dropdown.Menu>
        </Dropdown>
        </div>
      </div>
      </div>
    </Form>
  </main>;
}

createRoot(document.getElementById('root')!).render(<App />);
